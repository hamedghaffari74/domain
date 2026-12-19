extends Control
## Soft drifting clouds over the campaign map. They move slower than the map
## when scrolling (parallax) and drift sideways over time. Purely visual.
##
## The cloud parameters are generated once, and redraws are throttled to keep
## the campaign map cheap on weak phones. While the map is actively scrolling
## the layer redraws with it so the parallax stays smooth.

const PUFFS := [Vector2(-40, 6), Vector2(-14, -10), Vector2(16, -4), Vector2(42, 8), Vector2(0, 10)]
const RADII := [22.0, 28.0, 25.0, 18.0, 24.0]
const CLOUD_COUNT := 7
const IDLE_REDRAW_INTERVAL := 1.0 / 15.0
## One cloud is baked into a small transparent texture once, then every cloud
## is a single textured quad instead of ten draw_circle commands.
const CLOUD_TEX_SIZE := Vector2i(160, 144)
const CLOUD_ORIGIN := Vector2(66.0, 42.0)

var scroll := 0.0
var paused := false
var _time := 0.0
var _redraw_accum := 0.0
var _last_scroll := 0.0
var _clouds: Array[Dictionary] = []
var _cloud_tex: Texture2D = null
var _bake_vp: SubViewport = null
var _bake_started := false

class CloudBake extends Control:
	var layer
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		if layer != null:
			layer._draw_cloud_bake(self)

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	for i in CLOUD_COUNT:
		_clouds.append({
			"x": rng.randf(),
			"y": rng.randf(),
			"speed": rng.randf_range(5.0, 14.0),
			"s": rng.randf_range(0.8, 1.5),
		})

func _ready() -> void:
	_start_bake()

func _start_bake() -> void:
	if _bake_started or not is_inside_tree():
		return
	_bake_started = true
	_bake_vp = SubViewport.new()
	_bake_vp.size = CLOUD_TEX_SIZE
	_bake_vp.transparent_bg = true
	_bake_vp.disable_3d = true
	_bake_vp.gui_disable_input = true
	_bake_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_bake_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	add_child(_bake_vp)
	var canvas := CloudBake.new()
	canvas.layer = self
	canvas.size = Vector2(CLOUD_TEX_SIZE)
	_bake_vp.add_child(canvas)
	_bake_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	if not is_inside_tree() or not is_instance_valid(_bake_vp):
		return
	_bake_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_cloud_tex = _bake_vp.get_texture()
	# Transparent viewports store premultiplied alpha; blend accordingly so the
	# cloud puffs keep their original soft white brightness.
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	material = mat
	queue_redraw()

func _draw_cloud_bake(ci: CanvasItem) -> void:
	for k in PUFFS.size():
		var offset: Vector2 = PUFFS[k]
		var radius: float = RADII[k]
		ci.draw_circle(CLOUD_ORIGIN + offset + Vector2(26, 60), radius, Color(0.1, 0.15, 0.05, 0.06))
	for k in PUFFS.size():
		var offset: Vector2 = PUFFS[k]
		var radius: float = RADII[k]
		ci.draw_circle(CLOUD_ORIGIN + offset, radius, Color(1, 1, 1, 0.24))

func set_paused(value: bool) -> void:
	paused = value
	if not value:
		queue_redraw()

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if paused:
		return
	_time += delta
	_redraw_accum += delta
	var scrolling := not is_equal_approx(scroll, _last_scroll)
	_last_scroll = scroll
	if scrolling or _redraw_accum >= IDLE_REDRAW_INTERVAL:
		_redraw_accum = 0.0
		queue_redraw()

func _draw() -> void:
	var span: float = size.y + 500.0
	var wrap_w: float = size.x + 360.0
	for cloud in _clouds:
		var base := Vector2(float(cloud["x"]) * wrap_w, float(cloud["y"]) * span)
		var x: float = fposmod(base.x + _time * float(cloud["speed"]), wrap_w) - 180.0
		var y: float = fposmod(base.y - scroll * 0.35, span) - 250.0
		var s: float = float(cloud["s"])
		var p := Vector2(x, y)
		if _cloud_tex != null:
			draw_texture_rect(_cloud_tex, Rect2(p - CLOUD_ORIGIN * s, Vector2(CLOUD_TEX_SIZE) * s), false)
		else:
			_cloud(p, s)

func _cloud(c: Vector2, s: float) -> void:
	for k in PUFFS.size():
		var offset: Vector2 = PUFFS[k]
		var radius: float = RADII[k]
		draw_circle(c + offset * s + Vector2(26, 60) * s, radius * s, Color(0.1, 0.15, 0.05, 0.06))
	for k in PUFFS.size():
		var offset: Vector2 = PUFFS[k]
		var radius: float = RADII[k]
		draw_circle(c + offset * s, radius * s, Color(1, 1, 1, 0.24))
