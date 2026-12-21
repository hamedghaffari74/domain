extends Control
## Tall, vertically scrolling low-poly campaign map. Level 1 sits at the
## bottom and a winding dirt road climbs upward through one hex island per
## level, alternating left and right. Fully data-driven: setup(levels) takes
## CampaignManager's level list, so new levels extend the map with no code
## or layout changes. Unlocks and medals are read from CampaignManager on
## every redraw. Input (drag, inertia, clicks) is handled by the parent
## screen (campaign_select.gd), which calls level_at() and set_view().

signal celebration_finished
## Emitted once the cache chunks covering the current view are baked and the
## map can be shown at full frame rate.
signal map_ready

const UiArt := preload("res://scripts/ui/ui_art.gd")
const MapDecor := preload("res://scripts/ui/map_decor.gd")
const MapPreview := preload("res://scripts/ui/map_preview.gd")
const TeamColors := preload("res://scripts/core/team_colors.gd")
const DifficultyPresets := preload("res://scripts/core/difficulty.gd")

## Redraw throttling: scrolling/hover/celebration are crisp; idle ambient
## animation (ripples, flags, pulses) redraws far less often to save CPU/GPU
## on weak phones.
const IDLE_REDRAW_INTERVAL := 1.0 / 12.0
const ACTIVE_REDRAW_INTERVAL := 1.0 / 30.0
## Static map art is baked once into SubViewport texture chunks so scrolling
## only draws a couple of textured quads instead of re-issuing thousands of
## vector draw commands every frame on weak mobile GPUs.
const CHUNK_HEIGHT := 1024.0
const NODE_SPACING := 220.0
const TOP_MARGIN := 300.0
const BOTTOM_MARGIN := 190.0
const ISLAND_R := 54.0
const DEPTH := 22.0
const MAX_SWING := 170.0
## Island grass colors, cycled by position so every land looks different.
const THEMES := [Color(0.5, 0.78, 0.34), Color(0.88, 0.78, 0.44), Color(0.36, 0.68, 0.4), Color(0.66, 0.78, 0.36), Color(0.56, 0.74, 0.62), Color(0.84, 0.64, 0.4)]
## Royal gold/purple palette for the separate Crown Hunt map.
const CROWN_THEMES := [Color(0.88, 0.7, 0.32), Color(0.68, 0.54, 0.84), Color(0.86, 0.52, 0.44), Color(0.46, 0.72, 0.78), Color(0.92, 0.76, 0.48), Color(0.58, 0.52, 0.84)]
const CROWN_GROUND_A := Color(0.56, 0.46, 0.24)
const CROWN_GROUND_B := Color(0.68, 0.57, 0.31)
## Ironwall Siege palette: steel, bronze and warm sandstone.
const IRONWALL_THEMES := [Color(0.6, 0.55, 0.47), Color(0.75, 0.6, 0.36), Color(0.5, 0.52, 0.57), Color(0.67, 0.49, 0.31), Color(0.56, 0.58, 0.62), Color(0.78, 0.66, 0.42)]
const IRONWALL_GROUND_A := Color(0.33, 0.31, 0.28)
const IRONWALL_GROUND_B := Color(0.41, 0.37, 0.31)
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
var _redraw_accum := 0.0
var _last_hover_id := -999
var _last_hover_settlement := false
var _view_top := 0.0
var _view_bottom := 0.0
var _cel: Dictionary = {}
var _cel_t := -1.0
var _current := 1
var _crown_mode := false
var _ironwall_mode := false
var _paused := false

var _cache_root: Node = null
var _chunks: Array[Dictionary] = []
var _cache_dirty := true
var _cache_generation := 0
var _bake_active := false
var _cache_width := 1
var _map_ready_emitted := false

## Off-screen painter used by each bake chunk. Its parent Control is shifted
## up by chunk_top so every helper can draw in regular map coordinates.
class BakeCanvas extends Control:
	var map
	var chunk_top := 0.0
	var chunk_bottom := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if map != null:
			map._paint_static(self, chunk_top, chunk_bottom)

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	Loc.language_changed.connect(_on_language_changed)

func _on_language_changed(_code: String) -> void:
	# Titles and pill captions are baked into the map cache chunks.
	_invalidate_cache()

## Builds one island per level: mode 0 = campaign, 1 = Crown Hunt,
## 2 = Ironwall Siege. The level list is read from CampaignManager.
func setup(levels: Array, mode: int = 0) -> void:
	_crown_mode = mode == 1
	_ironwall_mode = mode == 2
	_nodes.clear()
	_shakes.clear()
	_cel = {}
	_cel_t = -1.0
	var themes: Array = CROWN_THEMES if _crown_mode else (IRONWALL_THEMES if _ironwall_mode else THEMES)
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
		_nodes.append({"id": level.id, "level": level, "theme": themes[i % themes.size()], "towers": towers, "map_size": ms, "pos": Vector2.ZERO})
	custom_minimum_size = Vector2(0.0, content_height())
	_rebuild()
	_invalidate_cache()
	queue_redraw()

func refresh(rebake_background: bool = true) -> void:
	if rebake_background:
		_invalidate_cache()
	queue_redraw()

func set_paused(value: bool) -> void:
	_paused = value
	if not value:
		queue_redraw()

func is_crown_map() -> bool:
	return _crown_mode

func is_ironwall_map() -> bool:
	return _ironwall_mode

func _is_campaign_map() -> bool:
	return not _crown_mode and not _ironwall_mode

func _is_unlocked_for_map(id: int) -> bool:
	if _crown_mode:
		return CampaignManager.get_crown_level(id) != null
	if _ironwall_mode:
		return CampaignManager.get_ironwall_level(id) != null
	return CampaignManager.is_level_unlocked(id)

func _is_completed_for_map(id: int) -> bool:
	if _crown_mode:
		return CampaignManager.is_crown_level_cleared_any(id)
	if _ironwall_mode:
		return CampaignManager.is_ironwall_level_cleared_any(id)
	return CampaignManager.is_level_completed(id)

func _current_map_focus_id() -> int:
	if _crown_mode:
		var crown_id: int = CampaignManager.get_current_crown_id()
		return crown_id if crown_id >= 1 else 1
	if _ironwall_mode:
		var ironwall_id: int = CampaignManager.get_current_ironwall_id()
		return ironwall_id if ironwall_id >= 1 else 1
	return CampaignManager.get_current_campaign_level_id()

func content_height() -> float:
	return TOP_MARGIN + BOTTOM_MARGIN + float(maxi(_nodes.size() - 1, 0)) * NODE_SPACING

## Visible map rows (map coordinates); only what is on screen is drawn.
func set_view(top: float, bottom: float) -> void:
	if is_equal_approx(top, _view_top) and is_equal_approx(bottom, _view_bottom):
		return
	_view_top = top
	_view_bottom = bottom
	# New rows entered/left the viewport: redraw immediately so scrolling stays
	# smooth without redrawing every frame while the map is idle.
	queue_redraw()

func node_y(id: int) -> float:
	for n in _nodes:
		if int(n["id"]) == id:
			return (n["pos"] as Vector2).y
	return -1.0

## True when a point in map coordinates hits the Riverbend village marker.
func settlement_at(p: Vector2) -> bool:
	if not _is_campaign_map():
		return false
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
	queue_redraw()

## Plays {level_id, difficulty (-1 = no medal), unlocked_level_id} from
## CampaignManager.consume_celebration(): medal pop, road fill, unlock burst.
func play_celebration(cel: Dictionary) -> void:
	if cel.is_empty():
		return
	_cel = cel
	_cel_t = 0.0
	_redraw_accum = 0.0
	queue_redraw()

func is_celebrating() -> bool:
	return _cel_t >= 0.0

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_rebuild()

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	# Bake the cached background chunks one per frame (visible chunks first) so
	# even opening the 30-level campaign map causes no long single-frame stall.
	if _cache_dirty:
		_setup_cache()
	if not _cache_dirty and not _bake_active and _has_unbaked_chunks():
		_bake_next_chunk()
	if _paused:
		return
	_time += delta
	if _cel_t >= 0.0:
		_cel_t += delta
		if _cel_t >= CEL_END:
			_cel_t = -1.0
			_cel = {}
			celebration_finished.emit()
	# Hover changes should feel instant even while the map is otherwise idle.
	if hover_id != _last_hover_id or hover_settlement != _last_hover_settlement:
		_last_hover_id = hover_id
		_last_hover_settlement = hover_settlement
		_redraw_accum = 0.0
		queue_redraw()
		return
	_redraw_accum += delta
	var active := _cel_t >= 0.0 or not _shakes.is_empty()
	var interval := ACTIVE_REDRAW_INTERVAL if active else IDLE_REDRAW_INTERVAL
	if _redraw_accum >= interval:
		_redraw_accum = 0.0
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
	_invalidate_cache()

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

# --- Background cache -------------------------------------------------------

func _invalidate_cache() -> void:
	_cache_generation += 1
	_bake_active = false
	_map_ready_emitted = false
	if _cache_root != null and is_instance_valid(_cache_root):
		_cache_root.queue_free()
	_cache_root = null
	_chunks.clear()
	_cache_dirty = true
	queue_redraw()

func _setup_cache() -> void:
	if not is_inside_tree() or size.x <= 1.0 or _nodes.is_empty():
		return
	# Wait until the parent screen has set the visible map slice.
	if _view_bottom <= _view_top + 1.0:
		return
	_cache_dirty = false
	if _cache_root != null and is_instance_valid(_cache_root):
		_cache_root.queue_free()
	_cache_root = Node.new()
	_cache_root.name = "MapBakeCache"
	add_child(_cache_root)
	_chunks.clear()
	_cache_width = maxi(1, int(ceil(size.x)))
	var total_h: float = content_height()
	var y := 0.0
	while y < total_h - 0.5:
		var h: float = minf(CHUNK_HEIGHT, total_h - y)
		# SubViewports are created lazily only for chunks near the viewport;
		# opening the map therefore bakes one screen instead of the whole map.
		_chunks.append({"y": y, "h": h, "vp": null, "canvas": null, "ready": false})
		y += CHUNK_HEIGHT

func _has_unbaked_chunks() -> bool:
	for chunk in _chunks:
		if not bool(chunk["ready"]):
			return true
	return false

func _pick_chunk_to_bake() -> int:
	if _view_bottom <= _view_top + 1.0:
		return -1
	var margin := 560.0
	var best := -1
	var best_overlap := 0.0
	for i in _chunks.size():
		if bool(_chunks[i]["ready"]) or _chunks[i]["vp"] != null:
			continue
		var y0: float = _chunks[i]["y"]
		var y1: float = y0 + float(_chunks[i]["h"])
		if y1 <= _view_top - margin or y0 >= _view_bottom + margin:
			continue
		# Prefer the chunk covering the most of the visible viewport.
		var overlap: float = minf(y1, _view_bottom) - maxf(y0, _view_top)
		if overlap < 0.0:
			overlap = 0.0
		if best == -1 or overlap > best_overlap:
			best = i
			best_overlap = overlap
	return best

func _bake_next_chunk() -> void:
	var idx := _pick_chunk_to_bake()
	if idx < 0 or idx >= _chunks.size():
		return
	_bake_active = true
	var gen := _cache_generation
	var chunk: Dictionary = _chunks[idx]
	var total_h: float = content_height()
	var chunk_y: float = chunk["y"]
	var chunk_h: float = chunk["h"]
	var vp := chunk["vp"] as SubViewport
	if vp == null:
		if _cache_root == null or not is_instance_valid(_cache_root):
			_cache_root = Node.new()
			_cache_root.name = "MapBakeCache"
			add_child(_cache_root)
		vp = SubViewport.new()
		vp.size = Vector2i(_cache_width, maxi(1, int(ceil(chunk_h))))
		vp.transparent_bg = false
		vp.disable_3d = true
		vp.gui_disable_input = true
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
		_cache_root.add_child(vp)
		var canvas := BakeCanvas.new()
		canvas.map = self
		canvas.chunk_top = chunk_y
		canvas.chunk_bottom = chunk_y + chunk_h
		canvas.position = Vector2(0.0, -chunk_y)
		canvas.size = Vector2(float(_cache_width), total_h)
		vp.add_child(canvas)
		chunk["vp"] = vp
		chunk["canvas"] = canvas
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	if gen != _cache_generation:
		return
	if is_instance_valid(vp):
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	chunk["ready"] = true
	_bake_active = false
	queue_redraw()
	_check_visible_ready()

func _check_visible_ready() -> void:
	if _map_ready_emitted or _chunks.is_empty() or _view_bottom <= _view_top:
		return
	for chunk in _chunks:
		var y0: float = chunk["y"]
		var y1: float = y0 + float(chunk["h"])
		if y1 <= _view_top or y0 >= _view_bottom:
			continue
		if not bool(chunk["ready"]) or chunk["vp"] == null:
			return
	_map_ready_emitted = true
	map_ready.emit()

# --- Drawing ---------------------------------------------------------------

func _visible(y: float, pad: float) -> bool:
	return y > _view_top - pad and y < _view_bottom + pad

func _paint_background(ci: CanvasItem, top: float, bottom: float) -> void:
	_paint_ground(ci, top, bottom)
	for patch in _patches:
		var py: float = (patch["pos"] as Vector2).y
		if py > top - 80.0 and py < bottom + 80.0:
			MapDecor.draw_patch(ci, patch, -1.0)
	_paint_road(ci, top, bottom)
	for item in _decor:
		var iy: float = (item["pos"] as Vector2).y
		if iy > top - 60.0 and iy < bottom + 60.0:
			MapDecor.draw_decor(ci, item, 0.0)

## Completely static map pass baked into the texture chunks: background, start
## pill, village marker and every level node (island, towers, title, medals).
## Only tiny overlays are painted live in _draw().
func _paint_static(ci: CanvasItem, top: float, bottom: float) -> void:
	_paint_background(ci, top, bottom)
	if _points.size() >= 2:
		var sp: Vector2 = _points[0]
		if sp.y > top - 60.0 and sp.y < bottom + 60.0:
			_paint_pill(ci, sp + Vector2(0, 4), "START", 16, Color(0.95, 0.85, 0.55), Color(0.45, 0.3, 0.16), Color(0.35, 0.22, 0.12))
	if _is_campaign_map() and _village_rect.size.x > 0.0 and _village_pos.y > top - 110.0 and _village_pos.y < bottom + 110.0:
		_paint_village_static(ci)
	var focus_id: int = _current_map_focus_id()
	for n in _nodes:
		var cy: float = (n["pos"] as Vector2).y
		if cy > top - 260.0 and cy < bottom + 260.0:
			_paint_node(ci, n, focus_id)

func _paint_ground(ci: CanvasItem, top: float, bottom: float) -> void:
	var h := content_height()
	var bottom_clamped: float = minf(bottom + 60.0, h)
	var y: float = floorf(maxf(top - 60.0, 0.0) / 40.0) * 40.0
	var ground_a: Color = CROWN_GROUND_A if _crown_mode else (IRONWALL_GROUND_A if _ironwall_mode else Color(0.44, 0.7, 0.3))
	var ground_b: Color = CROWN_GROUND_B if _crown_mode else (IRONWALL_GROUND_B if _ironwall_mode else Color(0.53, 0.77, 0.35))
	var w: float = maxf(size.x, 1.0) + 2.0
	while y < bottom_clamped:
		var t: float = y / maxf(h, 1.0)
		var col: Color = ground_a.lerp(ground_b, 0.5 + 0.5 * sin(t * 9.0))
		ci.draw_rect(Rect2(-1.0, y, w, 41.0), col)
		y += 40.0

func _paint_road(ci: CanvasItem, top: float, bottom: float) -> void:
	for k in _road.size():
		var seg: PackedVector2Array = _road[k]
		var sy0: float = minf(seg[0].y, seg[seg.size() - 1].y)
		var sy1: float = maxf(seg[0].y, seg[seg.size() - 1].y)
		if sy1 < top - 260.0 or sy0 > bottom + 260.0:
			continue
		var target := -1
		var dirt := false
		if k < _nodes.size():
			target = int(_nodes[k]["id"])
			dirt = (_nodes[k]["level"] as LevelData).is_playable() and _is_unlocked_for_map(target)
		_road_strip(ci, seg, dirt, true)

func _road_strip(ci: CanvasItem, pts: PackedVector2Array, dirt: bool, shadow: bool) -> void:
	var edge: Color
	var fill: Color
	if _crown_mode:
		edge = Color(0.52, 0.33, 0.16) if dirt else Color(0.45, 0.4, 0.5)
		fill = Color(0.86, 0.66, 0.32) if dirt else Color(0.7, 0.64, 0.74)
	elif _ironwall_mode:
		edge = Color(0.34, 0.28, 0.22) if dirt else Color(0.32, 0.33, 0.35)
		fill = Color(0.74, 0.6, 0.36) if dirt else Color(0.55, 0.56, 0.58)
	else:
		edge = Color(0.62, 0.44, 0.26) if dirt else Color(0.55, 0.57, 0.53)
		fill = Color(0.9, 0.76, 0.5) if dirt else Color(0.72, 0.73, 0.68)
	if shadow:
		var sh := PackedVector2Array()
		for p in pts:
			sh.append(p + Vector2(0, 5))
		ci.draw_polyline(sh, Color(0, 0, 0, 0.12), 30.0, true)
	ci.draw_polyline(pts, edge, 30.0, true)
	ci.draw_polyline(pts, fill, 22.0, true)
	if dirt:
		for i in range(2, pts.size() - 1, 4):
			ci.draw_circle(pts[i], 2.4, fill.darkened(0.18))

func _find_node(id: int) -> Dictionary:
	for n in _nodes:
		if int(n["id"]) == id:
			return n
	return {}

func _draw() -> void:
	if _nodes.is_empty() or _points.size() < 2:
		return
	_current = _current_map_focus_id()
	var cel_unlock: int = -1
	if _is_campaign_map():
		cel_unlock = int(_cel.get("unlocked_level_id", -1)) if _cel_t >= 0.0 and bool(_cel.get("level_newly_opened", true)) else -1
	if cel_unlock != -1 and _cel_t < CEL_UNLOCK_AT:
		_current = int(_cel.get("level_id", _current))
	# 1) Cached static map texture chunks (1-2 textured quads) or a procedural
	# fallback for the brief first frames while the first chunks bake.
	var missing_content := _chunks.is_empty() and _view_bottom > _view_top
	for chunk in _chunks:
		var y0: float = chunk["y"]
		var h: float = chunk["h"]
		if y0 + h < _view_top - 90.0 or y0 > _view_bottom + 90.0:
			continue
		if not bool(chunk["ready"]) or chunk["vp"] == null:
			missing_content = true
			continue
		var vp := chunk["vp"] as SubViewport
		if vp != null and is_instance_valid(vp):
			draw_texture_rect(vp.get_texture(), Rect2(0.0, y0, float(vp.size.x), float(vp.size.y)), false)
	if missing_content:
		_paint_static(self, _view_top, _view_bottom)
	# 2) Cheap animated/live overlays only.
	for patch in _patches:
		if str(patch["kind"]) == "pond":
			var py: float = (patch["pos"] as Vector2).y
			if py > _view_top - 80.0 and py < _view_bottom + 80.0:
				MapDecor.draw_patch_ripple(self, patch, _time)
	var cur_node: Dictionary = _find_node(_current)
	if not cur_node.is_empty():
		var cur_pos: Vector2 = cur_node["pos"]
		if _visible(cur_pos.y, 230.0):
			var mp := cur_pos + Vector2(0.0, -ISLAND_R * 0.55 - 48.0 + sin(_time * 3.2) * 6.0)
			var focus_pill := "PLAY"
			if _ironwall_mode and CampaignManager.has_any_ironwall_in_progress(_current):
				focus_pill = "RESUME"
			_pill(mp, focus_pill, 15, Color(1.0, 0.8, 0.25), Color(0.6, 0.36, 0.1), Color(0.4, 0.22, 0.06))
			var tip := mp + Vector2(0.0, 26.0)
			draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-9.0, -11.0), tip + Vector2(9.0, -11.0)]), Color(0.6, 0.36, 0.1))
	if hover_id != -1:
		var hn: Dictionary = _find_node(hover_id)
		if not hn.is_empty():
			var hc: Vector2 = hn["pos"]
			if _visible(hc.y, 230.0):
				var pulse: float = 0.5 + 0.5 * sin(_time * 4.0)
				draw_arc(hc, ISLAND_R * 1.08, 0.0, TAU, 36, Color(1.0, 0.92, 0.48, 0.45 + 0.25 * pulse), 3.0, true)
	if not _shakes.is_empty():
		for sid in _shakes.keys():
			var st: float = _time - float(_shakes[sid])
			if st >= 0.45:
				_shakes.erase(sid)
				continue
			var sn: Dictionary = _find_node(int(sid))
			if sn.is_empty():
				continue
			var sc: Vector2 = sn["pos"]
			var sa: float = 1.0 - st / 0.45
			draw_arc(sc, ISLAND_R * 1.1, 0.0, TAU, 32, Color(1.0, 0.32, 0.22, 0.7 * sa), 4.0, true)
	if _is_campaign_map() and hover_settlement and _visible(_village_pos.y, 130.0):
		var vpulse: float = 0.5 + 0.5 * sin(_time * 4.0)
		draw_arc(_village_pos, 52.0 + vpulse * 4.0, 0.0, TAU, 36, Color(1.0, 0.88, 0.42, 0.45 + vpulse * 0.25), 3.0, true)
		_pill(_village_pos + Vector2(0, -52), "VISIT VILLAGE", 14, Color(1.0, 0.9, 0.5), Color(0.55, 0.35, 0.1), Color(0.32, 0.2, 0.08))
	if _cel_t >= 0.0:
		_draw_celebration_fx(cel_unlock)
	_draw_fog()

func _draw_celebration_fx(cel_unlock: int) -> void:
	if cel_unlock != -1 and _cel_t >= CEL_UNLOCK_AT:
		var e: float = clampf((_cel_t - CEL_UNLOCK_AT) / CEL_UNLOCK_TIME, 0.0, 1.0)
		if e < 1.0:
			var n: Dictionary = _find_node(cel_unlock)
			if not n.is_empty():
				var c: Vector2 = n["pos"]
				draw_arc(c, ISLAND_R * (0.8 + e * 1.4), 0.0, TAU, 40, Color(1, 0.9, 0.4, 1.0 - e), 6.0 * (1.0 - e) + 1.0, true)
				for k in 10:
					var ang: float = TAU * float(k) / 10.0 + 0.3
					draw_circle(c + Vector2(cos(ang), sin(ang) * 0.7) * ISLAND_R * (0.6 + e * 1.6), 4.0 * (1.0 - e) + 0.5, Color(1, 0.95, 0.6, 1.0 - e))
	if _cel_t >= CEL_MEDAL_AT:
		var mid: int = int(_cel.get("level_id", -1))
		var mn: Dictionary = _find_node(mid)
		if not mn.is_empty():
			var mc: Vector2 = mn["pos"]
			var d: int = clampi(int(_cel.get("difficulty", 1)), 0, DifficultyPresets.COUNT - 1)
			var title_y: float = mc.y + (ISLAND_R * 0.55 + DEPTH) + 26.0
			var mpos := Vector2(mc.x + (float(d) - 1.0) * 30.0, title_y + 31.0)
			var g: float = clampf((_cel_t - CEL_MEDAL_AT) / 1.2, 0.0, 1.0)
			if g < 1.0:
				draw_circle(mpos, 12.0 + g * 30.0, Color(1.0, 0.88, 0.4, 0.55 * (1.0 - g)))
				draw_arc(mpos, 14.0 + g * 22.0, 0.0, TAU, 28, Color(1, 1, 1, 0.8 * (1.0 - g)), 2.5, true)

func _paint_village_static(ci: CanvasItem) -> void:
	var c := _village_pos
	MapDecor.ellipse(ci, c + Vector2(0, 10), 48.0, 19.0, Color(0, 0, 0, 0.15))
	MapDecor.ellipse(ci, c + Vector2(0, 5), 44.0, 18.0, Color(0.6, 0.8, 0.38))
	MapDecor.ellipse(ci, c + Vector2(-6, 2), 32.0, 12.0, Color(0.69, 0.85, 0.44))
	var houses := [
		{"pos": c + Vector2(-25, 7), "s": 0.85, "v": 0.1},
		{"pos": c + Vector2(2, 2), "s": 1.05, "v": 0.4},
		{"pos": c + Vector2(28, 9), "s": 0.8, "v": 0.7},
	]
	for item: Dictionary in houses:
		var house := item.duplicate()
		house["kind"] = "house"
		MapDecor.draw_decor(ci, house, 0.0)
	ci.draw_circle(c + Vector2(17, -10), 4.0, Color(0.55, 0.55, 0.52))
	ci.draw_circle(c + Vector2(17, -10), 2.2, Color(0.32, 0.42, 0.45))
	var pole := c + Vector2(-39, -20)
	ci.draw_line(pole, pole + Vector2(0, -20), Color(0.35, 0.23, 0.13), 2.0, true)
	var wave: float = sin(1.2) * 2.0
	ci.draw_colored_polygon(PackedVector2Array([pole + Vector2(0, -20), pole + Vector2(15, -15 + wave), pole + Vector2(0, -11)]), Color(0.9, 0.3, 0.26))
	_paint_pill(ci, c + Vector2(0, 33), "Riverbend Village", 15, Color(1.0, 0.96, 0.86), Color(0.45, 0.3, 0.16), Color(0.3, 0.2, 0.1))

func _draw_fog() -> void:
	if _view_top > TOP_MARGIN:
		return
	var fog_end: float = TOP_MARGIN - 110.0
	var fog_color: Color = Color(0.94, 0.86, 0.74) if _crown_mode else (Color(0.86, 0.82, 0.75) if _ironwall_mode else Color(0.93, 0.95, 0.97))
	var y := 0.0
	while y < fog_end:
		var a: float = 0.92 * pow(1.0 - y / fog_end, 1.4)
		draw_rect(Rect2(0.0, y, size.x, 10.0), Color(fog_color.r, fog_color.g, fog_color.b, a))
		y += 10.0
	var fog_text: String = "More crown trials await..." if _crown_mode else ("More fortresses await..." if _ironwall_mode else "More lands coming soon...")
	var text_col: Color = Color(0.52, 0.4, 0.24) if _crown_mode else (Color(0.46, 0.4, 0.33) if _ironwall_mode else Color(0.45, 0.5, 0.56))
	_text(self, Vector2(size.x * 0.5, 128.0), fog_text, 18, text_col)

func _paint_node(ci: CanvasItem, n: Dictionary, focus_id: int) -> void:
	var id: int = n["id"]
	var level: LevelData = n["level"]
	var c: Vector2 = n["pos"]
	var playable := level.is_playable()
	var unlocked: bool = playable and _is_unlocked_for_map(id)
	var completed: bool = _is_completed_for_map(id)
	var is_current: bool = unlocked and id == focus_id
	var theme: Color = n["theme"]
	if not unlocked:
		theme = MapDecor.grey(theme)
	_paint_island(ci, c, 1.0, theme, unlocked, is_current)
	if playable:
		_paint_towers(ci, n, c, 1.0, unlocked)
	if completed or is_current:
		_paint_flag(ci, c + Vector2(ISLAND_R * 0.62, -ISLAND_R * 0.12), Color(0.86, 0.2, 0.2) if completed else Color(1.0, 0.8, 0.25))
	var badge := c + Vector2(0, ISLAND_R * 0.55 + DEPTH * 0.5)
	ci.draw_circle(badge + Vector2(0, 3), 17.0, Color(0, 0, 0, 0.25))
	ci.draw_circle(badge, 17.0, Color(0.32, 0.22, 0.14) if unlocked else Color(0.3, 0.31, 0.33))
	ci.draw_circle(badge, 14.0, Color(0.98, 0.86, 0.5) if unlocked else Color(0.5, 0.52, 0.55))
	if unlocked:
		_text(ci, badge, str(id), 16, Color(0.35, 0.22, 0.12))
	else:
		UiArt.draw_lock(ci, badge, 8.0)
	var title_y: float = c.y + (ISLAND_R * 0.55 + DEPTH) + 26.0
	var title: String = level.get_title() if playable else "Coming soon"
	if unlocked:
		_paint_pill(ci, Vector2(c.x, title_y), title, 15, Color(1.0, 0.96, 0.86), Color(0.45, 0.3, 0.16), Color(0.3, 0.2, 0.1))
	else:
		_paint_pill(ci, Vector2(c.x, title_y), title, 15, Color(0.78, 0.79, 0.8), Color(0.42, 0.43, 0.45), Color(0.3, 0.31, 0.33))
	_paint_medals(ci, id, Vector2(c.x, title_y + 31.0))

func _paint_medals(ci: CanvasItem, id: int, row: Vector2) -> void:
	if _crown_mode:
		_paint_crown_marks(ci, id, row)
		return
	if _ironwall_mode:
		_paint_ironwall_marks(ci, id, row)
		return
	for d in DifficultyPresets.COUNT:
		var mpos := row + Vector2((float(d) - 1.0) * 30.0, 0.0)
		var earned: bool = CampaignManager.has_medal(id, d)
		ci.draw_circle(mpos + Vector2(0, 2), 13.0, Color(0, 0, 0, 0.18))
		UiArt.draw_medal(ci, mpos, 11.0, d, earned, 0.0, false)
		if not CampaignManager.is_difficulty_unlocked(id, d):
			ci.draw_circle(mpos, 8.0, Color(0.25, 0.26, 0.29, 0.85))
			UiArt.draw_lock(ci, mpos, 6.5)

## Crown Hunt completion marks: one little crown per difficulty (Easy /
## Normal / Hard), filled with the difficulty color once that difficulty is
## cleared. Replaces campaign medals on the crown map.
func _paint_crown_marks(ci: CanvasItem, id: int, row: Vector2) -> void:
	for d in DifficultyPresets.COUNT:
		var mpos := row + Vector2((float(d) - 1.0) * 31.0, 0.0)
		var earned: bool = CampaignManager.is_crown_level_completed(id, d)
		ci.draw_circle(mpos + Vector2(0, 2), 13.0, Color(0, 0, 0, 0.18))
		var base: Color = UiArt.difficulty_color(d) if earned else Color(0.46, 0.44, 0.52, 0.7)
		ci.draw_circle(mpos, 11.5, base.darkened(0.42))
		ci.draw_circle(mpos, 9.6, base)
		UiArt.draw_crown(ci, mpos, 6.0, Color(1.0, 0.9, 0.55) if earned else Color(0.78, 0.78, 0.82, 0.55), earned)

## Ironwall Siege completion marks: one bronze shield per difficulty.
func _paint_ironwall_marks(ci: CanvasItem, id: int, row: Vector2) -> void:
	for d in DifficultyPresets.COUNT:
		var mpos := row + Vector2((float(d) - 1.0) * 31.0, 0.0)
		var earned: bool = CampaignManager.is_ironwall_level_completed(id, d)
		ci.draw_circle(mpos + Vector2(0, 2), 13.0, Color(0, 0, 0, 0.18))
		var base: Color = UiArt.difficulty_color(d) if earned else Color(0.46, 0.44, 0.42, 0.7)
		ci.draw_circle(mpos, 11.5, base.darkened(0.46))
		ci.draw_circle(mpos, 9.6, base)
		UiArt.draw_ironwall_shield(ci, mpos, 6.6, Color(1.0, 0.86, 0.55) if earned else Color(0.78, 0.78, 0.8, 0.55), earned)

func _paint_island(ci: CanvasItem, c: Vector2, s: float, theme: Color, unlocked: bool, current: bool) -> void:
	var rx: float = ISLAND_R * s
	var ry: float = ISLAND_R * 0.55 * s
	var depth: float = DEPTH * s
	MapDecor.ellipse(ci, c + Vector2(6, depth + 10), rx * 1.08, ry * 0.9, Color(0, 0, 0, 0.18))
	if current:
		MapDecor.ellipse(ci, c + Vector2(0, depth * 0.5), rx * (1.22 + 0.5 * 0.08), ry * (1.5 + 0.5 * 0.1), Color(1.0, 0.85, 0.3, 0.3 + 0.5 * 0.2))
	var top := MapDecor.hex_flat(c, rx, ry)
	var bottom := MapDecor.hex_flat(c + Vector2(0, depth), rx, ry)
	var soil: Color = Color(0.62, 0.42, 0.26) if unlocked else Color(0.45, 0.44, 0.44)
	var shades := [soil.darkened(0.22), soil, soil.lightened(0.08)]
	var lip: float = 5.0 * s
	for i in 3:
		ci.draw_colored_polygon(PackedVector2Array([top[i], top[i + 1], bottom[i + 1], bottom[i]]), shades[i])
		ci.draw_colored_polygon(PackedVector2Array([top[i], top[i + 1], top[i + 1] + Vector2(0, lip), top[i] + Vector2(0, lip)]), theme.darkened(0.28))
	ci.draw_colored_polygon(top, theme)
	ci.draw_colored_polygon(MapDecor.hex_flat(c + Vector2(-rx * 0.06, -ry * 0.08), rx * 0.8, ry * 0.75), theme.lightened(0.1))

func _paint_towers(ci: CanvasItem, n: Dictionary, c: Vector2, s: float, unlocked: bool) -> void:
	var ms: Vector2 = n["map_size"]
	var towers: Array = n["towers"]
	for t: Dictionary in towers:
		var lp: Vector2 = (t["p"] as Vector2) / Vector2(maxf(ms.x, 1.0), maxf(ms.y, 1.0))
		var p := c + Vector2(lp.x * ISLAND_R * 1.3, lp.y * ISLAND_R * 0.75) * s
		var col: Color = TeamColors.for_owner(int(t["o"]))
		if not unlocked:
			col = MapDecor.grey(col)
		var gate: bool = int(t.get("role", 0)) == 1
		if gate:
			ci.draw_circle(p + Vector2(0, -6.0 * s), 7.4 * s, Color(0.92, 0.7, 0.36, 0.9) if unlocked else Color(0.55, 0.55, 0.55, 0.8))
		MapDecor.ellipse(ci, p + Vector2(1, 1), (7.4 if gate else 6.0) * s, (3.0 if gate else 2.5) * s, Color(0, 0, 0, 0.22))
		var w: float = 8.6 if gate else 7.0
		var h: float = 13.0 if gate else 11.0
		ci.draw_rect(Rect2(p.x - w * 0.5 * s, p.y - h * s, w * s, h * s), Color(0.86, 0.84, 0.8) if unlocked else Color(0.62, 0.62, 0.62))
		ci.draw_colored_polygon(PackedVector2Array([Vector2(p.x - (w * 0.5 + 1.5) * s, p.y - (h - 1.0) * s), Vector2(p.x, p.y - (h + 8.0) * s), Vector2(p.x + (w * 0.5 + 1.5) * s, p.y - (h - 1.0) * s)]), col)

func _paint_flag(ci: CanvasItem, base: Vector2, col: Color) -> void:
	var top := base + Vector2(0, -34)
	ci.draw_line(base, top, Color(0.36, 0.24, 0.14), 2.5, true)
	var wave: float = sin(base.x) * 2.5
	ci.draw_colored_polygon(PackedVector2Array([top, top + Vector2(18, 5 + wave), top + Vector2(0, 12)]), col)
	ci.draw_colored_polygon(PackedVector2Array([top + Vector2(0, 6), top + Vector2(18, 5 + wave), top + Vector2(0, 12)]), col.darkened(0.15))

func _pill(c: Vector2, text: String, font_size: int, bg: Color, border: Color, text_color: Color) -> void:
	_paint_pill(self, c, text, font_size, bg, border, text_color)

func _paint_pill(ci: CanvasItem, c: Vector2, text: String, font_size: int, bg: Color, border: Color, text_color: Color) -> void:
	var shown: String = Loc.t(text)
	var w: float = _font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 26.0
	var hh: float = float(font_size) + 14.0
	var key := "%s|%s|%d" % [bg.to_html(), border.to_html(), font_size]
	if not _boxes.has(key):
		_boxes[key] = UiArt.panel_style(bg, border, int(hh * 0.5), 3)
	var rect := Rect2(c - Vector2(w, hh) * 0.5, Vector2(w, hh))
	ci.draw_style_box(_boxes[key] as StyleBox, rect)
	_text(ci, c, shown, font_size, text_color)

func _text(ci: CanvasItem, c: Vector2, text: String, fs: int, color: Color, outline: int = 0) -> void:
	var shown: String = Loc.t(text)
	var w: float = _font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var pos := Vector2(c.x - w * 0.5, c.y + (_font.get_ascent(fs) - _font.get_descent(fs)) * 0.5)
	if outline > 0:
		ci.draw_string_outline(_font, pos, shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, outline, Color(0, 0, 0, 0.55))
	ci.draw_string(_font, pos, shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)

static func _ease_back(t: float) -> float:
	var u: float = t - 1.0
	return 1.0 + 2.70158 * u * u * u + 1.70158 * u * u

