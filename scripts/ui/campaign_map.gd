extends Control
## Tall, vertically scrolling low-poly campaign map. Level 1 sits at the
## bottom and a winding dirt road climbs upward through one hex island per
## level, alternating left and right. Fully data-driven: setup(levels) takes
## CampaignManager's level list, so new levels extend the map with no code
## or layout changes. Unlocks and medals are read from CampaignManager on
## every redraw. Input (drag, inertia, clicks) is handled by the parent
## screen (campaign_select.gd), which calls level_at() and set_view().

signal celebration_finished

const UiArt := preload("res://scripts/ui/ui_art.gd")
const MapDecor := preload("res://scripts/ui/map_decor.gd")
const MapPreview := preload("res://scripts/ui/map_preview.gd")
const TeamColors := preload("res://scripts/core/team_colors.gd")
const DifficultyPresets := preload("res://scripts/core/difficulty.gd")

const NODE_SPACING := 220.0
const TOP_MARGIN := 300.0
const BOTTOM_MARGIN := 190.0
const ISLAND_R := 54.0
const DEPTH := 22.0
const MAX_SWING := 170.0
## Island grass colors, cycled by position so every land looks different.
const THEMES := [Color(0.5, 0.78, 0.34), Color(0.88, 0.78, 0.44), Color(0.36, 0.68, 0.4), Color(0.66, 0.78, 0.36), Color(0.56, 0.74, 0.62), Color(0.84, 0.64, 0.4)]
## Celebration timeline (seconds): medal pop, road fill, unlock burst.
const CEL_MEDAL_AT := 0.15
const CEL_MEDAL_POP := 0.45
const CEL_ROAD_AT := 0.6
const CEL_ROAD_TIME := 1.3
const CEL_UNLOCK_AT := 1.9
const CEL_UNLOCK_TIME := 0.9
const CEL_END := 3.1

## Level id under the pointer (set by the parent screen); -1 for none.
var hover_id := -1
## Settlement marker hover (set by the parent screen).
var hover_settlement := false

var _village_pos := Vector2.ZERO
var _village_rect := Rect2()

var _nodes: Array[Dictionary] = []
var _points := PackedVector2Array()
var _road: Array[PackedVector2Array] = []
var _road_pts := PackedVector2Array()
var _decor: Array[Dictionary] = []
var _patches: Array[Dictionary] = []
var _boxes: Dictionary = {}
var _shakes: Dictionary = {}
var _font: Font
var _time := 0.0
var _view_top := 0.0
var _view_bottom := 100000.0
var _cel: Dictionary = {}
var _cel_t := -1.0
var _current := 1

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font

## Builds one island per level (LevelData list in campaign order).
func setup(levels: Array) -> void:
	_nodes.clear()
	for i in levels.size():
		var level: LevelData = levels[i]
		var info: Dictionary = {}
		if level.is_playable() and not level.layout_path.is_empty():
			info = MapPreview.read_layout(level.layout_path)
		var towers: Array = (info.get("towers", []) as Array).duplicate()
		towers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["p"] as Vector2).y < (b["p"] as Vector2).y)
		var ms := Vector2(40, 40)
		var ms_v: Variant = info.get("map_size", ms)
		if ms_v is Vector2:
			ms = ms_v
		_nodes.append({"id": level.id, "level": level, "theme": THEMES[i % THEMES.size()], "towers": towers, "map_size": ms, "pos": Vector2.ZERO})
	custom_minimum_size = Vector2(0.0, content_height())
	_rebuild()
	queue_redraw()

func refresh() -> void:
	queue_redraw()

func content_height() -> float:
	return TOP_MARGIN + BOTTOM_MARGIN + float(maxi(_nodes.size() - 1, 0)) * NODE_SPACING

## Visible map rows (map coordinates); only what is on screen is drawn.
func set_view(top: float, bottom: float) -> void:
	_view_top = top
	_view_bottom = bottom

func node_y(id: int) -> float:
	for n in _nodes:
		if int(n["id"]) == id:
			return (n["pos"] as Vector2).y
	return -1.0

## True when a point in map coordinates hits the Riverbend village marker.
func settlement_at(p: Vector2) -> bool:
	return _village_rect.has_point(p)

## Level id at a point in map coordinates (island, title or medals), or -1.
func level_at(p: Vector2) -> int:
	for n in _nodes:
		var c: Vector2 = n["pos"]
		var rect := Rect2(c - Vector2(ISLAND_R * 1.3, ISLAND_R * 0.8), Vector2(ISLAND_R * 2.6, ISLAND_R * 0.8 + 125.0))
		if rect.has_point(p):
			return int(n["id"])
	return -1

## Short "no" wiggle for a locked level.
func shake(id: int) -> void:
	_shakes[id] = _time

## Plays {level_id, difficulty (-1 = no medal), unlocked_level_id} from
## CampaignManager.consume_celebration(): medal pop, road fill, unlock burst.
func play_celebration(cel: Dictionary) -> void:
	if cel.is_empty():
		return
	_cel = cel
	_cel_t = 0.0

func is_celebrating() -> bool:
	return _cel_t >= 0.0

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_rebuild()

func _process(delta: float) -> void:
	_time += delta
	if _cel_t >= 0.0:
		_cel_t += delta
		if _cel_t >= CEL_END:
			_cel_t = -1.0
			_cel = {}
			celebration_finished.emit()
	queue_redraw()

# --- Layout ----------------------------------------------------------------

func _rebuild() -> void:
	if size.x <= 1.0:
		return
	var h := content_height()
	var swing: float = clampf(size.x * 0.5 - 120.0, 40.0, MAX_SWING)
	_points = PackedVector2Array([Vector2(size.x * 0.5, h - 45.0)])
	for i in _nodes.size():
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var p := Vector2(size.x * 0.5 + side * swing * (0.78 + 0.22 * sin(float(i) * 2.3)), h - BOTTOM_MARGIN - float(i) * NODE_SPACING)
		_nodes[i]["pos"] = p
		_points.append(p)
	_points.append(Vector2(size.x * 0.5, TOP_MARGIN - 230.0))
	_road.clear()
	_road_pts = PackedVector2Array()
	for k in _points.size() - 1:
		var seg := _bezier(_points[k], _points[k + 1], 24)
		_road.append(seg)
		_road_pts.append_array(seg)
	# The village sits beside the road start, below level 1, so it is visible
	# as soon as the campaign map opens.
	var side_offset: float = clampf(size.x * 0.31, 105.0, 280.0)
	_village_pos = Vector2(size.x * 0.5 - side_offset, h - 88.0)
	_village_rect = Rect2(_village_pos - Vector2(92.0, 56.0), Vector2(184.0, 112.0))
	_build_decor()

## S-curve between two road points (vertical tangents).
func _bezier(a: Vector2, b: Vector2, steps: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var pull: float = absf(b.y - a.y) * 0.55
	var c1 := a + Vector2(0, -pull)
	var c2 := b + Vector2(0, pull)
	for s in steps + 1:
		var t: float = float(s) / float(steps)
		var u: float = 1.0 - t
		pts.append(a * (u * u * u) + c1 * (3.0 * u * u * t) + c2 * (3.0 * u * t * t) + b * (t * t * t))
	return pts

func _build_decor() -> void:
	_decor.clear()
	_patches.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7331
	var h := content_height()
	var y0 := TOP_MARGIN - 150.0
	for _k in int(h / 140.0):
		var p := Vector2(rng.randf() * size.x, rng.randf_range(y0, h))
		var rx := rng.randf_range(40.0, 110.0)
		var pond := rng.randf() < 0.2
		if pond and _near_road(p, rx + 20.0):
			pond = false
		_patches.append({"pos": p, "rx": rx, "ry": rx * rng.randf_range(0.3, 0.45), "v": rng.randf(), "kind": "pond" if pond else "grass"})
	# Forest along both edges gives the map depth.
	var y := y0
	while y < h:
		for side in 2:
			var x: float = rng.randf_range(8.0, 70.0)
			if side == 1:
				x = size.x - x
			_decor.append({"pos": Vector2(x, y + rng.randf_range(-10.0, 10.0)), "s": rng.randf_range(1.0, 1.5), "v": rng.randf(), "kind": "pine" if rng.randf() < 0.7 else "tree"})
		y += 34.0
	# Scattered trees, rocks, flowers, houses and keeps away from the road.
	for _k in int(h * maxf(size.x, 1.0) / 7000.0):
		var p := Vector2(rng.randf_range(60.0, maxf(size.x - 60.0, 61.0)), rng.randf_range(y0, h - 10.0))
		if _near_road(p, 46.0):
			continue
		var roll := rng.randf()
		var kind := "castle"
		if roll < 0.28:
			kind = "pine"
		elif roll < 0.52:
			kind = "tree"
		elif roll < 0.65:
			kind = "bush"
		elif roll < 0.78:
			kind = "flowers"
		elif roll < 0.88:
			kind = "rock"
		elif roll < 0.95:
			kind = "house"
		_decor.append({"pos": p, "s": rng.randf_range(0.8, 1.25), "v": rng.randf(), "kind": kind})
	_decor.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["pos"] as Vector2).y < (b["pos"] as Vector2).y)

func _near_road(p: Vector2, dist: float) -> bool:
	for q in _road_pts:
		if p.distance_squared_to(q) < dist * dist:
			return true
	for n in _nodes:
		var c: Vector2 = n["pos"]
		if absf(p.x - c.x) < ISLAND_R * 1.5 + dist * 0.5 and p.y > c.y - ISLAND_R - 30.0 and p.y < c.y + 160.0:
			return true
	return false

# --- Drawing ---------------------------------------------------------------

func _visible(y: float, pad: float) -> bool:
	return y > _view_top - pad and y < _view_bottom + pad

func _draw() -> void:
	if _nodes.is_empty() or _points.size() < 2:
		return
	# The island unlock animation only plays when the level opens for the
	# first time (a new difficulty on an already open level only unlocks its
	# medal slot).
	var cel_unlock: int = int(_cel.get("unlocked_level_id", -1)) if _cel_t >= 0.0 and bool(_cel.get("level_newly_opened", true)) else -1
	_current = CampaignManager.get_current_campaign_level_id()
	if cel_unlock != -1 and _cel_t < CEL_UNLOCK_AT:
		_current = int(_cel.get("level_id", _current))
	_draw_ground()
	for patch in _patches:
		if _visible((patch["pos"] as Vector2).y, 80.0):
			MapDecor.draw_patch(self, patch, _time)
	_draw_road(cel_unlock)
	for item in _decor:
		if _visible((item["pos"] as Vector2).y, 60.0):
			MapDecor.draw_decor(self, item, _time)
	_draw_start()
	_draw_village_marker()
	for n in _nodes:
		if _visible((n["pos"] as Vector2).y, 230.0):
			_draw_node(n, cel_unlock)
	_draw_fog()

func _draw_ground() -> void:
	var h := content_height()
	var bottom: float = minf(_view_bottom + 60.0, h)
	var y: float = floorf(maxf(_view_top - 60.0, 0.0) / 40.0) * 40.0
	while y < bottom:
		var t: float = y / maxf(h, 1.0)
		var col: Color = Color(0.44, 0.7, 0.3).lerp(Color(0.53, 0.77, 0.35), 0.5 + 0.5 * sin(t * 9.0))
		draw_rect(Rect2(0.0, y, size.x, 40.0), col)
		y += 40.0

func _draw_road(cel_unlock: int) -> void:
	for k in _road.size():
		var seg: PackedVector2Array = _road[k]
		if not _visible(seg[0].y, 260.0) and not _visible(seg[seg.size() - 1].y, 260.0):
			continue
		var target := -1
		var dirt := false
		if k < _nodes.size():
			target = int(_nodes[k]["id"])
			dirt = (_nodes[k]["level"] as LevelData).is_playable() and CampaignManager.is_level_unlocked(target)
		if cel_unlock != -1 and target == cel_unlock:
			_road_strip(seg, false, true)
			var fill: float = clampf((_cel_t - CEL_ROAD_AT) / CEL_ROAD_TIME, 0.0, 1.0)
			var count: int = int(round(fill * float(seg.size() - 1))) + 1
			if count >= 2:
				_road_strip(seg.slice(0, count), true, false)
		else:
			_road_strip(seg, dirt, true)

func _road_strip(pts: PackedVector2Array, dirt: bool, shadow: bool) -> void:
	var edge: Color = Color(0.62, 0.44, 0.26) if dirt else Color(0.55, 0.57, 0.53)
	var fill: Color = Color(0.9, 0.76, 0.5) if dirt else Color(0.72, 0.73, 0.68)
	if shadow:
		var sh := PackedVector2Array()
		for p in pts:
			sh.append(p + Vector2(0, 5))
		draw_polyline(sh, Color(0, 0, 0, 0.12), 30.0, true)
	draw_polyline(pts, edge, 30.0, true)
	draw_polyline(pts, fill, 22.0, true)
	if dirt:
		for i in range(2, pts.size() - 1, 4):
			draw_circle(pts[i], 2.4, fill.darkened(0.18))

func _draw_start() -> void:
	var p: Vector2 = _points[0]
	if _visible(p.y, 60.0):
		_pill(p + Vector2(0, 4), "START", 16, Color(0.95, 0.85, 0.55), Color(0.45, 0.3, 0.16), Color(0.35, 0.22, 0.12))

## Low-poly village marker: three cottages on a grass patch, a name plate and
## a hover prompt. Clicking it in campaign_select.gd opens the settlement.
func _draw_village_marker() -> void:
	if _village_rect.size.x <= 0.0 or not _visible(_village_pos.y, 90.0):
		return
	var c := _village_pos
	var hover_scale: float = 1.06 if hover_settlement else 1.0
	MapDecor.ellipse(self, c + Vector2(0, 10), 48.0 * hover_scale, 19.0 * hover_scale, Color(0, 0, 0, 0.15))
	MapDecor.ellipse(self, c + Vector2(0, 5), 44.0 * hover_scale, 18.0 * hover_scale, Color(0.6, 0.8, 0.38))
	MapDecor.ellipse(self, c + Vector2(-6, 2), 32.0 * hover_scale, 12.0 * hover_scale, Color(0.69, 0.85, 0.44))
	var houses := [
		{"pos": c + Vector2(-25, 7), "s": 0.85, "v": 0.1},
		{"pos": c + Vector2(2, 2), "s": 1.05, "v": 0.4},
		{"pos": c + Vector2(28, 9), "s": 0.8, "v": 0.7},
	]
	for item: Dictionary in houses:
		var house := item.duplicate()
		house["kind"] = "house"
		MapDecor.draw_decor(self, house, _time)
	# A little well and a flag mark it as a settlement, not a lone cottage.
	draw_circle(c + Vector2(17, -10), 4.0, Color(0.55, 0.55, 0.52))
	draw_circle(c + Vector2(17, -10), 2.2, Color(0.32, 0.42, 0.45))
	var pole := c + Vector2(-39, -20)
	draw_line(pole, pole + Vector2(0, -20), Color(0.35, 0.23, 0.13), 2.0, true)
	var wave: float = sin(_time * 3.6 + 1.2) * 2.0
	draw_colored_polygon(PackedVector2Array([pole + Vector2(0, -20), pole + Vector2(15, -15 + wave), pole + Vector2(0, -11)]), Color(0.9, 0.3, 0.26))
	if hover_settlement:
		var pulse: float = 0.5 + 0.5 * sin(_time * 4.0)
		draw_arc(c, 52.0 + pulse * 4.0, 0.0, TAU, 36, Color(1.0, 0.88, 0.42, 0.45 + pulse * 0.25), 3.0, true)
		_pill(c + Vector2(0, -52), "VISIT VILLAGE", 14, Color(1.0, 0.9, 0.5), Color(0.55, 0.35, 0.1), Color(0.32, 0.2, 0.08))
	_pill(c + Vector2(0, 33), "Riverbend Village", 15, Color(1.0, 0.96, 0.86), Color(0.45, 0.3, 0.16), Color(0.3, 0.2, 0.1))

func _draw_fog() -> void:
	if _view_top > TOP_MARGIN:
		return
	var fog_end: float = TOP_MARGIN - 110.0
	var y := 0.0
	while y < fog_end:
		var a: float = 0.92 * pow(1.0 - y / fog_end, 1.4)
		draw_rect(Rect2(0.0, y, size.x, 10.0), Color(0.93, 0.95, 0.97, a))
		y += 10.0
	_text(Vector2(size.x * 0.5, 128.0), "More lands coming soon...", 18, Color(0.45, 0.5, 0.56))

func _draw_node(n: Dictionary, cel_unlock: int) -> void:
	var id: int = n["id"]
	var level: LevelData = n["level"]
	var c: Vector2 = n["pos"]
	if _shakes.has(id):
		var st: float = _time - float(_shakes[id])
		if st < 0.45:
			c.x += sin(st * 55.0) * 7.0 * (1.0 - st / 0.45)
		else:
			_shakes.erase(id)
	var playable := level.is_playable()
	var unlocked: bool = playable and CampaignManager.is_level_unlocked(id)
	var unlock_t := -1.0
	if id == cel_unlock:
		unlock_t = (_cel_t - CEL_UNLOCK_AT) / CEL_UNLOCK_TIME
		unlocked = unlock_t >= 0.0
	var completed: bool = CampaignManager.is_level_completed(id)
	var is_current: bool = unlocked and id == _current
	var theme: Color = n["theme"]
	if not unlocked:
		theme = MapDecor.grey(theme)
	var s := 1.0
	if unlock_t >= 0.0 and unlock_t < 1.0:
		s = 1.0 + sin(unlock_t * PI) * 0.18
	if id == hover_id and unlocked:
		s *= 1.05
	_draw_island(c, s, theme, unlocked, is_current)
	if playable:
		_draw_towers(n, c, s, unlocked)
	if completed or is_current:
		_draw_flag(c + Vector2(ISLAND_R * 0.62, -ISLAND_R * 0.12) * s, Color(0.86, 0.2, 0.2) if completed else Color(1.0, 0.8, 0.25))
	var badge := c + Vector2(0, (ISLAND_R * 0.55 + DEPTH * 0.5) * s)
	draw_circle(badge + Vector2(0, 3), 17.0, Color(0, 0, 0, 0.25))
	draw_circle(badge, 17.0, Color(0.32, 0.22, 0.14) if unlocked else Color(0.3, 0.31, 0.33))
	draw_circle(badge, 14.0, Color(0.98, 0.86, 0.5) if unlocked else Color(0.5, 0.52, 0.55))
	if unlocked:
		_text(badge, str(id), 16, Color(0.35, 0.22, 0.12))
	else:
		UiArt.draw_lock(self, badge, 8.0)
	if unlock_t >= 0.0 and unlock_t < 1.0:
		var e: float = unlock_t
		draw_arc(c, ISLAND_R * (0.8 + e * 1.4), 0.0, TAU, 40, Color(1, 0.9, 0.4, 1.0 - e), 6.0 * (1.0 - e) + 1.0, true)
		for k in 10:
			var a: float = TAU * float(k) / 10.0 + 0.3
			draw_circle(c + Vector2(cos(a), sin(a) * 0.7) * ISLAND_R * (0.6 + e * 1.6), 4.0 * (1.0 - e) + 0.5, Color(1, 0.95, 0.6, 1.0 - e))
		UiArt.draw_lock(self, badge + Vector2(0, -e * 60.0), 8.0, Color(0.93, 0.93, 0.96, 1.0 - e))
	if is_current:
		var mp := c + Vector2(0, -ISLAND_R * 0.55 * s - 48.0 + sin(_time * 3.2) * 6.0)
		_pill(mp, "PLAY", 15, Color(1.0, 0.8, 0.25), Color(0.6, 0.36, 0.1), Color(0.4, 0.22, 0.06))
		var tip := mp + Vector2(0, 26)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-9, -11), tip + Vector2(9, -11)]), Color(0.6, 0.36, 0.1))
	var title_y: float = c.y + (ISLAND_R * 0.55 + DEPTH) * s + 26.0
	var title: String = level.get_title() if playable else "Coming soon"
	if unlocked:
		_pill(Vector2(c.x, title_y), title, 15, Color(1.0, 0.96, 0.86), Color(0.45, 0.3, 0.16), Color(0.3, 0.2, 0.1))
	else:
		_pill(Vector2(c.x, title_y), title, 15, Color(0.78, 0.79, 0.8), Color(0.42, 0.43, 0.45), Color(0.3, 0.31, 0.33))
	_draw_medals(id, Vector2(c.x, title_y + 31.0))

func _draw_medals(id: int, row: Vector2) -> void:
	var mcel := -1
	if _cel_t >= 0.0 and int(_cel.get("level_id", -1)) == id:
		mcel = int(_cel.get("difficulty", -1))
	for d in DifficultyPresets.COUNT:
		var mpos := row + Vector2((float(d) - 1.0) * 30.0, 0.0)
		var earned: bool = CampaignManager.has_medal(id, d)
		var r := 11.0
		draw_circle(mpos + Vector2(0, 2), 13.0, Color(0, 0, 0, 0.18))
		if d == mcel:
			var mt: float = (_cel_t - CEL_MEDAL_AT) / CEL_MEDAL_POP
			if mt < 0.0:
				earned = false
			else:
				r = 11.0 * (0.3 + 0.7 * _ease_back(minf(mt, 1.0)))
				var g: float = clampf((_cel_t - CEL_MEDAL_AT) / 1.2, 0.0, 1.0)
				draw_circle(mpos, 12.0 + g * 30.0, Color(1.0, 0.88, 0.4, 0.55 * (1.0 - g)))
				draw_arc(mpos, 14.0 + g * 22.0, 0.0, TAU, 28, Color(1, 1, 1, 0.8 * (1.0 - g)), 2.5, true)
		UiArt.draw_medal(self, mpos, r, d, earned, _time if earned else 0.0, false)
		# Locked difficulty on this level: small lock over the medal slot.
		if not CampaignManager.is_difficulty_unlocked(id, d):
			draw_circle(mpos, 8.0, Color(0.25, 0.26, 0.29, 0.85))
			UiArt.draw_lock(self, mpos, 6.5)

func _draw_island(c: Vector2, s: float, theme: Color, unlocked: bool, current: bool) -> void:
	var rx: float = ISLAND_R * s
	var ry: float = ISLAND_R * 0.55 * s
	var depth: float = DEPTH * s
	MapDecor.ellipse(self, c + Vector2(6, depth + 10), rx * 1.08, ry * 0.9, Color(0, 0, 0, 0.18))
	if current:
		var pulse: float = 0.5 + 0.5 * sin(_time * 3.0)
		MapDecor.ellipse(self, c + Vector2(0, depth * 0.5), rx * (1.22 + pulse * 0.08), ry * (1.5 + pulse * 0.1), Color(1.0, 0.85, 0.3, 0.3 + pulse * 0.2))
	var top := MapDecor.hex_flat(c, rx, ry)
	var bottom := MapDecor.hex_flat(c + Vector2(0, depth), rx, ry)
	var soil: Color = Color(0.62, 0.42, 0.26) if unlocked else Color(0.45, 0.44, 0.44)
	var shades := [soil.darkened(0.22), soil, soil.lightened(0.08)]
	var lip: float = 5.0 * s
	for i in 3:
		draw_colored_polygon(PackedVector2Array([top[i], top[i + 1], bottom[i + 1], bottom[i]]), shades[i])
		draw_colored_polygon(PackedVector2Array([top[i], top[i + 1], top[i + 1] + Vector2(0, lip), top[i] + Vector2(0, lip)]), theme.darkened(0.28))
	draw_colored_polygon(top, theme)
	draw_colored_polygon(MapDecor.hex_flat(c + Vector2(-rx * 0.06, -ry * 0.08), rx * 0.8, ry * 0.75), theme.lightened(0.1))

func _draw_towers(n: Dictionary, c: Vector2, s: float, unlocked: bool) -> void:
	var ms: Vector2 = n["map_size"]
	var towers: Array = n["towers"]
	for t: Dictionary in towers:
		var lp: Vector2 = (t["p"] as Vector2) / Vector2(maxf(ms.x, 1.0), maxf(ms.y, 1.0))
		var p := c + Vector2(lp.x * ISLAND_R * 1.3, lp.y * ISLAND_R * 0.75) * s
		var col: Color = TeamColors.for_owner(int(t["o"]))
		if not unlocked:
			col = MapDecor.grey(col)
		MapDecor.ellipse(self, p + Vector2(1, 1), 6.0 * s, 2.5 * s, Color(0, 0, 0, 0.22))
		draw_rect(Rect2(p.x - 3.5 * s, p.y - 11.0 * s, 7.0 * s, 11.0 * s), Color(0.86, 0.84, 0.8) if unlocked else Color(0.62, 0.62, 0.62))
		draw_colored_polygon(PackedVector2Array([Vector2(p.x - 5.0 * s, p.y - 10.0 * s), Vector2(p.x, p.y - 19.0 * s), Vector2(p.x + 5.0 * s, p.y - 10.0 * s)]), col)

func _draw_flag(base: Vector2, col: Color) -> void:
	var top := base + Vector2(0, -34)
	draw_line(base, top, Color(0.36, 0.24, 0.14), 2.5, true)
	var wave: float = sin(_time * 4.0 + base.x) * 2.5
	draw_colored_polygon(PackedVector2Array([top, top + Vector2(18, 5 + wave), top + Vector2(0, 12)]), col)
	draw_colored_polygon(PackedVector2Array([top + Vector2(0, 6), top + Vector2(18, 5 + wave), top + Vector2(0, 12)]), col.darkened(0.15))

func _pill(c: Vector2, text: String, font_size: int, bg: Color, border: Color, text_color: Color) -> void:
	var w: float = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 26.0
	var hh: float = float(font_size) + 14.0
	var key := "%s|%s|%d" % [bg.to_html(), border.to_html(), font_size]
	if not _boxes.has(key):
		_boxes[key] = UiArt.panel_style(bg, border, int(hh * 0.5), 3)
	var rect := Rect2(c - Vector2(w, hh) * 0.5, Vector2(w, hh))
	draw_rect(Rect2(rect.position + Vector2(3, 4), rect.size), Color(0, 0, 0, 0.0))
	draw_style_box(_boxes[key] as StyleBox, rect)
	_text(c, text, font_size, text_color)

func _text(c: Vector2, text: String, fs: int, color: Color, outline: int = 0) -> void:
	var w: float = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var pos := Vector2(c.x - w * 0.5, c.y + (_font.get_ascent(fs) - _font.get_descent(fs)) * 0.5)
	if outline > 0:
		draw_string_outline(_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, outline, Color(0, 0, 0, 0.55))
	draw_string(_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)

static func _ease_back(t: float) -> float:
	var u: float = t - 1.0
	return 1.0 + 2.70158 * u * u * u + 1.70158 * u * u

