extends Control
## The living, true-top-down village view.
##
## Draws the whole settlement in code (terrain, roads, plaza, pond, trees,
## fences and buildings), handles hover/click on plots, and animates the
## windmill sails, wheat, smoke, fountain and water. State is read from
## SettlementManager on every draw, so a purchase or upgrade simply calls
## refresh() and the next frame shows the new building level.
##
## All layout data comes from SettlementConfig: adding a plot or a village
## does not touch this script. The view paints in a fixed 1280x720 world and
## scales it to the available control area, so the same layout works on any
## window size or phone aspect ratio.

signal plot_clicked(plot_id: int)
signal future_clicked

const Config := preload("res://scripts/settlement/settlement_config.gd")
const Art := preload("res://scripts/settlement/settlement_art.gd")

## Height reserved at the top for the HUD bar, in screen pixels.
var top_inset := 0.0
var village_id := Config.DEFAULT_VILLAGE
var hover_plot := -1

## 30 fps redraw is plenty for the village animation (windmill, water, smoke)
## and cuts vector drawing cost roughly in half on weak phones.
const REDRAW_INTERVAL := 1.0 / 30.0
var _time := 0.0
var _redraw_accum := 0.0
var _plot_defs: Array[Dictionary] = []
var _decor: Array[Dictionary] = []
var _grass_patches: Array[Dictionary] = []
var _future_rect := Config.RIVERBEND_FUTURE_RECT
var _village_name := "Riverbend"
var _hover_future := false
var _paths: Array[PackedVector2Array] = []
var _path_widths: Array[float] = []

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(true)

func _ready() -> void:
	mouse_exited.connect(_on_mouse_exited)

func setup(new_village_id: String) -> void:
	village_id = new_village_id
	_village_name = Config.village_name(village_id)
	_plot_defs = Config.plots(village_id)
	_future_rect = Config.RIVERBEND_FUTURE_RECT
	_build_decor()
	_build_paths()
	queue_redraw()

func refresh() -> void:
	queue_redraw()

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_redraw_accum += delta
	if _redraw_accum >= REDRAW_INTERVAL:
		_redraw_accum = 0.0
		queue_redraw()

# --- Layout ----------------------------------------------------------------

func _scale_factor() -> float:
	var available := size.y - top_inset
	if size.x <= 1.0 or available <= 1.0:
		return 1.0
	return minf(size.x / Config.WORLD_SIZE.x, available / Config.WORLD_SIZE.y)

func _world_origin() -> Vector2:
	var s := _scale_factor()
	var available := size.y - top_inset
	return Vector2((size.x - Config.WORLD_SIZE.x * s) * 0.5, top_inset + (available - Config.WORLD_SIZE.y * s) * 0.5)

func hit_plot(screen_pos: Vector2) -> int:
	var s := _scale_factor()
	if s <= 0.0:
		return -1
	var p := (screen_pos - _world_origin()) / s
	for info in _plot_defs:
		var rect_value: Variant = info.get("rect", Rect2())
		if rect_value is Rect2 and (rect_value as Rect2).has_point(p):
			return int(info.get("id", -1))
	return -1

func hit_future(screen_pos: Vector2) -> bool:
	var s := _scale_factor()
	if s <= 0.0 or Config.is_future_village(village_id):
		return false
	var p := (screen_pos - _world_origin()) / s
	return _future_rect.has_point(p)

func _sort_decor() -> void:
	_decor.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a["pos"] as Vector2).y < (b["pos"] as Vector2).y)

# --- Decor generation ------------------------------------------------------

func _build_decor() -> void:
	_decor.clear()
	_grass_patches.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4217
	for i in 26:
		_grass_patches.append({
			"pos": Vector2(rng.randf_range(0.0, Config.WORLD_SIZE.x), rng.randf_range(0.0, Config.WORLD_SIZE.y)),
			"rx": rng.randf_range(30.0, 85.0),
			"ry": rng.randf_range(12.0, 30.0),
		})
	var blocked: Array[Rect2] = []
	for info in _plot_defs:
		var rect_value: Variant = info.get("rect", Rect2())
		if rect_value is Rect2:
			blocked.append((rect_value as Rect2).grow(18.0))
	blocked.append(_future_rect.grow(24.0))
	blocked.append(Rect2(70.0, 585.0, 235.0, 135.0))
	blocked.append(Rect2(592.0, 0.0, 96.0, 720.0))
	blocked.append(Rect2(0.0, 322.0, 1280.0, 76.0))
	blocked.append(Rect2(500.0, 645.0, 280.0, 75.0))
	blocked.append(Rect2(540.0, 300.0, 200.0, 120.0))
	# Forest border.
	var y := 24.0
	while y < Config.WORLD_SIZE.y:
		_decor.append({"kind": "pine" if rng.randf() < 0.65 else "tree", "pos": Vector2(rng.randf_range(18.0, 55.0), y), "s": rng.randf_range(0.9, 1.25), "fruit": false})
		_decor.append({"kind": "pine" if rng.randf() < 0.65 else "tree", "pos": Vector2(Config.WORLD_SIZE.x - rng.randf_range(18.0, 55.0), y), "s": rng.randf_range(0.9, 1.25), "fruit": false})
		y += rng.randf_range(48.0, 72.0)
	for x in range(70, 1210, 80):
		if x < 560 or x > 720:
			if rng.randf() < 0.55:
				_decor.append({"kind": "tree", "pos": Vector2(float(x) + rng.randf_range(-12.0, 12.0), 18.0), "s": rng.randf_range(0.75, 1.0), "fruit": false})
	# Scattered nature, never on top of a plot or the roads.
	var attempts := 0
	while _decor.size() < 70 and attempts < 220:
		attempts += 1
		var p := Vector2(rng.randf_range(45.0, Config.WORLD_SIZE.x - 45.0), rng.randf_range(55.0, Config.WORLD_SIZE.y - 30.0))
		var inside := false
		for rect in blocked:
			if rect.has_point(p):
				inside = true
				break
		if inside:
			continue
		var roll := rng.randf()
		var kind := "tree"
		if roll < 0.28:
			kind = "pine"
		elif roll < 0.5:
			kind = "bush"
		elif roll < 0.66:
			kind = "flowers"
		elif roll < 0.82:
			kind = "rock"
		_decor.append({"kind": kind, "pos": p, "s": rng.randf_range(0.65, 1.1), "fruit": kind == "tree" and rng.randf() < 0.25})
	# Hand-placed props around the plaza and pond.
	_decor.append({"kind": "tree", "pos": Vector2(1020.0, 686.0), "s": 1.2, "fruit": true})
	_decor.append({"kind": "tree", "pos": Vector2(880.0, 690.0), "s": 1.0, "fruit": true})
	_decor.append({"kind": "flowers", "pos": Vector2(348.0, 682.0), "s": 1.1, "fruit": false})
	_decor.append({"kind": "flowers", "pos": Vector2(955.0, 368.0), "s": 1.0, "fruit": false})
	_decor.append({"kind": "bench", "pos": Vector2(530.0, 320.0), "s": 1.0, "fruit": false})
	_decor.append({"kind": "bench", "pos": Vector2(750.0, 400.0), "s": 1.0, "fruit": false})
	_decor.append({"kind": "lamp", "pos": Vector2(545.0, 288.0), "s": 1.0, "fruit": false})
	_decor.append({"kind": "lamp", "pos": Vector2(735.0, 288.0), "s": 1.0, "fruit": false})
	_decor.append({"kind": "lamp", "pos": Vector2(545.0, 438.0), "s": 1.0, "fruit": false})
	_decor.append({"kind": "lamp", "pos": Vector2(735.0, 438.0), "s": 1.0, "fruit": false})
	_decor.append({"kind": "stall", "pos": Vector2(788.0, 330.0), "s": 1.0, "fruit": false})
	_sort_decor()

func _build_paths() -> void:
	_paths.clear()
	_path_widths.clear()
	# Main road cross: north-south and the plaza street.
	_paths.append(PackedVector2Array([Vector2(640.0, 720.0), Vector2(640.0, 360.0), Vector2(640.0, 0.0)]))
	_path_widths.append(34.0)
	_paths.append(PackedVector2Array([Vector2(0.0, 360.0), Vector2(640.0, 360.0), Vector2(1280.0, 360.0)]))
	_path_widths.append(30.0)
	for info in _plot_defs:
		var rect_value: Variant = info.get("rect", Rect2())
		if not (rect_value is Rect2):
			continue
		var rect: Rect2 = rect_value
		var cx := rect.get_center().x
		var top_row := rect.get_center().y < 360.0
		var start := Vector2(cx, rect.end.y) if top_row else Vector2(cx, rect.position.y)
		_paths.append(PackedVector2Array([start, Vector2(cx, 360.0)]))
		_path_widths.append(18.0)

# --- Drawing ---------------------------------------------------------------

func _draw() -> void:
	# Letterbox fills so odd aspect ratios still look intentional.
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.3, 0.48, 0.24))
	var s := _scale_factor()
	var origin := _world_origin()
	draw_set_transform(origin, 0.0, Vector2(s, s))
	var world := Rect2(Vector2.ZERO, Config.WORLD_SIZE)
	Art.draw_grass(self, world, Art.GRASS)
	for patch in _grass_patches:
		Art.draw_grass_patch(self, patch["pos"], patch["rx"], patch["ry"], Art.GRASS_DARK if int(patch["rx"]) % 2 == 0 else Art.GRASS_LIGHT)
	Art.draw_pond(self, Vector2(185.0, 648.0), 102.0, 48.0, _time)
	for i in _paths.size():
		Art.draw_path(self, _paths[i], _path_widths[i])
	Art.draw_plaza(self, Vector2(640.0, 360.0), 86.0, _time)
	for item in _decor:
		_draw_decor(item)
	_draw_plots()
	if not Config.is_future_village(village_id):
		Art.draw_future_district(self, _future_rect, _time)
		var future_text := Config.future_village_text()
		Art.text_centered(self, Vector2(_future_rect.get_center().x, _future_rect.end.y + 18.0), future_text, 12, Color(0.22, 0.3, 0.19), 3, Color(1, 1, 1, 0.25))
	Art.draw_entrance_sign(self, Vector2(640.0, 682.0), _village_name)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_decor(item: Dictionary) -> void:
	var pos: Vector2 = item["pos"]
	var scale_value: float = float(item["s"])
	var fruit := bool(item.get("fruit", false))
	match str(item["kind"]):
		"tree":
			Art.draw_tree(self, pos, scale_value, _time, fruit)
		"pine":
			Art.draw_pine(self, pos, scale_value, _time)
		"rock":
			Art.draw_rock(self, pos, scale_value)
		"bush":
			Art.draw_bush(self, pos, scale_value)
		"flowers":
			Art.draw_flowers(self, pos, scale_value)
		"lamp":
			Art.draw_lamp(self, pos, _time)
		"bench":
			Art.draw_bench(self, pos, scale_value)
		"stall":
			Art.draw_stall(self, pos, scale_value)

func _draw_plots() -> void:
	for info in _plot_defs:
		var plot_id := int(info.get("id", -1))
		var rect_value: Variant = info.get("rect", Rect2())
		if plot_id < 0 or not (rect_value is Rect2):
			continue
		var rect: Rect2 = rect_value
		var unlocked := SettlementManager.is_plot_unlocked(plot_id, village_id)
		var hovered := hover_plot == plot_id and not _hover_future
		Art.draw_plot_base(self, rect, unlocked, hovered)
		var gap_top := rect.get_center().y > 360.0
		Art.draw_fence_rect(self, rect.grow(-6.0), gap_top, Color(0.58, 0.4, 0.22) if unlocked else Color(0.48, 0.44, 0.35))
		var data := SettlementManager.get_plot(plot_id, village_id)
		var building_id := str(data.get("building", ""))
		if building_id.is_empty():
			Art.draw_empty_marker(self, rect, unlocked, int(data.get("cost", 0)))
		else:
			var level := int(data.get("level", 1))
			match building_id:
				"house":
					Art.draw_house(self, rect, level, _time)
				"farm":
					Art.draw_farm(self, rect, level, _time)
				"warehouse":
					Art.draw_warehouse(self, rect, level, _time)
				"windmill":
					Art.draw_windmill(self, rect, level, _time)
				"workshop":
					Art.draw_workshop(self, rect, level, _time)
			var label := "%s  ·  Lv %d" % [Config.building_name(building_id), level]
			Art.pill(self, Vector2(rect.get_center().x, rect.end.y - 21.0), label, 13, Color(0.33, 0.24, 0.15, 0.9), Color(0.58, 0.44, 0.27), Color(0.98, 0.9, 0.7))
		if hovered:
			var hint := "View" if not building_id.is_empty() else ("Build" if unlocked else "Unlock")
			Art.pill(self, Vector2(rect.get_center().x, rect.position.y + 18.0), hint, 12, Color(1.0, 0.86, 0.38, 0.95), Color(0.6, 0.4, 0.12), Color(0.35, 0.22, 0.08))

# --- Input -----------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		var id := hit_plot(motion.position)
		var over_future := id == -1 and hit_future(motion.position)
		if id != hover_plot or over_future != _hover_future:
			hover_plot = id
			_hover_future = over_future
			queue_redraw()
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if id != -1 or over_future else Control.CURSOR_ARROW
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT and button.pressed:
			var id := hit_plot(button.position)
			if id != -1:
				AudioManager.play_ui(&"select")
				plot_clicked.emit(id)
				accept_event()
			elif hit_future(button.position):
				future_clicked.emit()
				accept_event()

func _on_mouse_exited() -> void:
	if hover_plot != -1 or _hover_future:
		hover_plot = -1
		_hover_future = false
		queue_redraw()
