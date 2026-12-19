extends Control
## Cinematic main-menu background, drawn entirely in code so DOMAIN keeps
## shipping without image assets: deep navy gradient, warm dusk glow, a
## twinkling star field, two low-poly mountain ridges, drifting mist, slow
## gold embers and a soft vignette.
##
## Everything is derived from the control size, so the picture adapts to any
## window shape. It is deliberately light for the mobile renderer: no
## textures, no shaders, roughly a hundred primitives per frame.

const TOP_COLOR := Color(0.043, 0.063, 0.098)
const BOTTOM_COLOR := Color(0.012, 0.018, 0.028)
const RIDGE_FAR := Color(0.055, 0.075, 0.105)
const RIDGE_NEAR := Color(0.026, 0.036, 0.052)
const GOLD := Color(0.96, 0.76, 0.42)
const STAR_COUNT := 48
const EMBER_COUNT := 22
const RIDGE_SEGMENTS := 9
const GLOW_LAYERS := 8

## Warm dusk glow behind the horizon.
const HORIZON_PUFFS: Array[Dictionary] = [
	{"x": 0.18, "y": 0.74, "radius": 0.40, "speed": 0.0035, "alpha": 0.024},
	{"x": 0.62, "y": 0.79, "radius": 0.52, "speed": 0.0022, "alpha": 0.020},
	{"x": 0.92, "y": 0.72, "radius": 0.38, "speed": 0.0040, "alpha": 0.018},
]

const REDRAW_INTERVAL := 1.0 / 15.0

var _time := 0.0
var _redraw_accum := 0.0
var _stars: Array[Dictionary] = []
var _embers: Array[Dictionary] = []
var _ridge_far := PackedVector2Array()
var _ridge_near := PackedVector2Array()
var _ridge_far_edge := PackedVector2Array()
var _ridge_near_edge := PackedVector2Array()
var _rng := RandomNumberGenerator.new()
var _backdrop_tex: Texture2D = null
var _bake_vp: SubViewport = null
var _bake_dirty := true
var _bake_active := false
var _bake_gen := 0

class BackdropBake extends Control:
	var bg
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		if bg != null:
			bg._paint_backdrop(self)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.seed = 20260614
	_create_particles()
	resized.connect(_on_resized)
	_rebuild_ridges.call_deferred()

func _on_resized() -> void:
	_invalidate_backdrop()
	_rebuild_ridges()

func _invalidate_backdrop() -> void:
	_bake_gen += 1
	_bake_active = false
	_bake_dirty = true
	_backdrop_tex = null
	if _bake_vp != null and is_instance_valid(_bake_vp):
		_bake_vp.queue_free()
	_bake_vp = null
	queue_redraw()

func _start_bake() -> void:
	if _bake_active or not is_inside_tree() or size.x < 8.0 or size.y < 8.0:
		return
	_bake_dirty = false
	_bake_active = true
	var gen := _bake_gen
	var win := get_window()
	var tex_scale: float = 1.0
	if win != null and size.x > 1.0:
		tex_scale = clampf(float(win.size.x) / size.x, 1.0, 2.0)
	if _bake_vp != null and is_instance_valid(_bake_vp):
		_bake_vp.queue_free()
	_bake_vp = SubViewport.new()
	_bake_vp.size = Vector2i(maxi(1, int(ceil(size.x * tex_scale))), maxi(1, int(ceil(size.y * tex_scale))))
	_bake_vp.transparent_bg = false
	_bake_vp.disable_3d = true
	_bake_vp.gui_disable_input = true
	_bake_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_bake_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	add_child(_bake_vp)
	var canvas := BackdropBake.new()
	canvas.bg = self
	canvas.size = size
	canvas.scale = Vector2(tex_scale, tex_scale)
	_bake_vp.add_child(canvas)
	_bake_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	if gen != _bake_gen or not is_inside_tree() or not is_instance_valid(_bake_vp):
		return
	_bake_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_backdrop_tex = _bake_vp.get_texture()
	_bake_active = false
	queue_redraw()

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _bake_dirty and not _bake_active:
		_start_bake()
	_time += delta
	for i in _embers.size():
		var ember: Dictionary = _embers[i]
		ember["y"] = float(ember["y"]) - float(ember["speed"]) * delta
		if float(ember["y"]) < -0.03:
			ember["y"] = 1.03
			ember["x"] = _rng.randf()
			ember["phase"] = _rng.randf_range(0.0, TAU)
	# Only embers move now; the heavy gradient/glow/ridges backdrop is baked
	# once into a texture, so menus stay smooth even on weak mobile GPUs.
	_redraw_accum += delta
	if _redraw_accum >= REDRAW_INTERVAL:
		_redraw_accum = 0.0
		queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 8.0 or h < 8.0:
		return
	if _backdrop_tex != null:
		draw_texture_rect(_backdrop_tex, Rect2(0.0, 0.0, w, h), false)
	else:
		_paint_backdrop(self)
	_draw_embers(w, h)

func _paint_backdrop(ci: CanvasItem) -> void:
	var w := size.x
	var h := size.y
	if w < 8.0 or h < 8.0:
		return
	# Base vertical gradient (per-vertex colors on a full-screen quad).
	ci.draw_polygon(
		PackedVector2Array([Vector2(0.0, 0.0), Vector2(w, 0.0), Vector2(w, h), Vector2(0.0, h)]),
		PackedColorArray([TOP_COLOR, TOP_COLOR, BOTTOM_COLOR, BOTTOM_COLOR])
	)
	_draw_stars(ci, w, h)
	# Cool moon glow high on the right and a warm horizon behind the ridges.
	_draw_glow(ci, Vector2(w * 0.79, h * 0.20), h * 0.46, Color(0.42, 0.55, 0.78, 0.022))
	ci.draw_set_transform(Vector2(w * 0.5, h * 0.60), 0.0, Vector2(1.0, 0.22))
	_draw_glow(ci, Vector2.ZERO, w * 0.46, Color(GOLD.r, GOLD.g, GOLD.b, 0.030))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_ridges(ci, w, h)
	_draw_mist(ci, w, h)
	# Ground fade keeps the menu text readable over the mountains.
	ci.draw_polygon(
		PackedVector2Array([Vector2(0.0, h * 0.80), Vector2(w, h * 0.80), Vector2(w, h), Vector2(0.0, h)]),
		PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.62), Color(0, 0, 0, 0.62)])
	)
	_draw_vignette(ci, w, h)

# --- Particles -------------------------------------------------------------------

func _create_particles() -> void:
	_stars.clear()
	for i in STAR_COUNT:
		_stars.append({
			"x": _rng.randf(),
			"y": _rng.randf_range(0.0, 0.56),
			"size": _rng.randf_range(0.7, 1.9),
			"phase": _rng.randf_range(0.0, TAU),
			"speed": _rng.randf_range(0.25, 1.1),
		})
	_embers.clear()
	for i in EMBER_COUNT:
		_embers.append({
			"x": _rng.randf(),
			"y": _rng.randf(),
			"speed": _rng.randf_range(0.008, 0.026),
			"sway": _rng.randf_range(0.35, 1.1),
			"phase": _rng.randf_range(0.0, TAU),
			"size": _rng.randf_range(0.8, 2.1),
		})

func _draw_stars(ci: CanvasItem, w: float, h: float) -> void:
	for star in _stars:
		var twinkle: float = 0.5 + 0.5 * sin(float(star["phase"]))
		var alpha: float = 0.10 + 0.30 * twinkle
		var pos := Vector2(float(star["x"]) * w, float(star["y"]) * h)
		var radius: float = float(star["size"]) * (0.85 + 0.3 * twinkle)
		ci.draw_circle(pos, radius, Color(0.82, 0.88, 1.0, alpha))

func _draw_embers(w: float, h: float) -> void:
	for ember in _embers:
		var x: float = float(ember["x"]) * w + sin(_time * float(ember["sway"]) + float(ember["phase"])) * w * 0.012
		var y: float = float(ember["y"]) * h
		var pulse: float = 0.55 + 0.45 * sin(_time * 2.2 + float(ember["phase"]))
		var radius: float = float(ember["size"])
		draw_circle(Vector2(x, y), radius + 2.4, Color(GOLD.r, GOLD.g, GOLD.b, 0.035 * pulse))
		draw_circle(Vector2(x, y), radius, Color(GOLD.r, GOLD.g, GOLD.b, 0.30 * pulse))

func _draw_mist(ci: CanvasItem, w: float, h: float) -> void:
	for puff in HORIZON_PUFFS:
		var x: float = fposmod(float(puff["x"]), 1.2) - 0.1
		var center := Vector2(x * w, float(puff["y"]) * h)
		ci.draw_set_transform(center, 0.0, Vector2(1.0, 0.22))
		ci.draw_circle(Vector2.ZERO, float(puff["radius"]) * w, Color(0.55, 0.62, 0.74, float(puff["alpha"])))
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

# --- Scenery -----------------------------------------------------------------------

func _draw_glow(ci: CanvasItem, center: Vector2, radius: float, tint: Color) -> void:
	for i in range(GLOW_LAYERS, 0, -1):
		var t := float(i) / float(GLOW_LAYERS)
		ci.draw_circle(center, radius * t, Color(tint.r, tint.g, tint.b, tint.a * (1.0 - t + 0.2)))

func _rebuild_ridges() -> void:
	if size.x < 8.0 or size.y < 8.0:
		return
	_ridge_far = _make_ridge(size.x, size.y, 0.71, 0.11, 3)
	_ridge_near = _make_ridge(size.x, size.y, 0.85, 0.08, 17)
	_ridge_far_edge = _ridge_far.slice(1, _ridge_far.size() - 1)
	_ridge_near_edge = _ridge_near.slice(1, _ridge_near.size() - 1)
	queue_redraw()

func _make_ridge(w: float, h: float, base: float, amplitude: float, salt: int) -> PackedVector2Array:
	var ridge_rng := RandomNumberGenerator.new()
	ridge_rng.seed = 7391 + salt
	var points := PackedVector2Array()
	points.append(Vector2(0.0, h))
	for i in RIDGE_SEGMENTS + 1:
		var t := float(i) / float(RIDGE_SEGMENTS)
		var peak := ridge_rng.randf_range(0.15, 1.0)
		points.append(Vector2(t * w, h * (base - amplitude * peak)))
	points.append(Vector2(w, h))
	return points

func _draw_ridges(ci: CanvasItem, _w: float, _h: float) -> void:
	if _ridge_far.size() < 3:
		_rebuild_ridges()
		if _ridge_far.size() < 3:
			return
	ci.draw_colored_polygon(_ridge_far, RIDGE_FAR)
	ci.draw_polyline(_ridge_far_edge, Color(0.55, 0.66, 0.82, 0.10), 1.0, true)
	ci.draw_colored_polygon(_ridge_near, RIDGE_NEAR)
	ci.draw_polyline(_ridge_near_edge, Color(0.95, 0.76, 0.45, 0.10), 1.0, true)

func _draw_vignette(ci: CanvasItem, w: float, h: float) -> void:
	const BANDS := 10
	const BAND := 6.0
	for i in BANDS:
		var inset := float(i) * BAND
		ci.draw_rect(
			Rect2(Vector2(inset, inset), Vector2(w - inset * 2.0, h - inset * 2.0)),
			Color(0.0, 0.0, 0.0, 0.020),
			false,
			BAND
		)
