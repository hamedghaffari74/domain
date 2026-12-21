extends Camera3D
## Frames the playfield and supports player zoom + pan on every level.
##
## The camera is orthographic and tilted, so `size` is the vertical view height
## in world units and the map's depth is foreshortened on screen by sin(pitch).
## `configure()` computes the overview fit for the current viewport, applies an
## optional closer start zoom, and every level can then zoom (mouse wheel,
## pinch, +/- buttons) and pan (drag empty ground, two-finger drag, wheel-drag
## or right/middle mouse drag). Zooming keeps the ground point under the pinch
## centre / cursor fixed so maps zoom where the player is looking.

## Playfield footprint including the perimeter walls and margins.
@export var map_size := Vector2(45.0, 29.0)
## World-space center of the playfield.
@export var map_center := Vector2.ZERO
@export var camera_height := 34.0
@export var pitch_degrees := 56.0
## Water margin kept around the walls so towers never touch the screen edge.
@export var padding := 0.6

## Overview is 100%; users can pull back a little further or zoom in for detail.
const MIN_ZOOM := 0.85
const MAX_ZOOM := 3.2
const ZOOM_BUTTON_FACTOR := 1.2
const WHEEL_ZOOM_FACTOR := 1.12
## How far past the map edge the view may pan (fraction of map half-size),
## only while zoomed in, so edge towers can be pulled clear of HUD corners.
const PAN_OVERSCROLL_X := 0.18
const PAN_OVERSCROLL_Z := 0.14

signal zoom_changed(zoom: float, min_zoom: float, max_zoom: float)

var _base_size := 24.0
var _zoom := 1.0
var _default_zoom := 1.0
var _focus := Vector2.ZERO
var _viewport_size := Vector2(1152.0, 648.0)

func _ready() -> void:
	get_viewport().size_changed.connect(_fit_to_viewport)
	configure(map_size, map_center)

## Called by the level controller with the layout's map size. `start_zoom`
## values above 1.0 open closer than the full-map overview; `start_focus`
## defaults to the map center.
func configure(new_map_size: Vector2, new_center: Vector2 = Vector2.ZERO, start_zoom: float = 1.0, start_focus: Vector2 = Vector2.INF) -> void:
	map_size = new_map_size
	map_center = new_center
	_default_zoom = clampf(start_zoom, MIN_ZOOM, MAX_ZOOM)
	_zoom = _default_zoom
	_focus = map_center if start_focus == Vector2.INF else start_focus
	_fit_to_viewport()
	zoom_changed.emit(_zoom, MIN_ZOOM, MAX_ZOOM)

func get_zoom() -> float:
	return _zoom

func get_default_zoom() -> float:
	return _default_zoom

func get_min_zoom() -> float:
	return MIN_ZOOM

func get_max_zoom() -> float:
	return MAX_ZOOM

func get_focus() -> Vector2:
	return _focus

func get_viewport_world_size() -> Vector2:
	var aspect := _viewport_size.x / maxf(_viewport_size.y, 1.0)
	return Vector2(size * aspect, size / maxf(sin(deg_to_rad(pitch_degrees)), 0.001))

func _fit_to_viewport() -> void:
	_viewport_size = get_viewport().get_visible_rect().size
	if _viewport_size.x <= 0.0 or _viewport_size.y <= 0.0:
		return
	var aspect := _viewport_size.x / _viewport_size.y
	var projected_depth := map_size.y * sin(deg_to_rad(pitch_degrees))
	var fit_height := projected_depth + padding * 2.0
	var fit_width := (map_size.x + padding * 2.0) / aspect
	_base_size = maxf(fit_height, fit_width)
	_focus = _clamp_focus(_focus, _zoom)
	_apply_view()

func _apply_view() -> void:
	size = _base_size / _zoom
	var pitch := deg_to_rad(pitch_degrees)
	position = Vector3(_focus.x, camera_height, _focus.y + camera_height / tan(pitch))

## Clamp a ground focus point while zoomed so the map cannot be dragged out of
## sight. At overview zoom the map stays centered.
func _clamp_focus(candidate: Vector2, zoom: float) -> Vector2:
	var aspect := _viewport_size.x / maxf(_viewport_size.y, 1.0)
	var view_size := _base_size / zoom
	var half_w := view_size * aspect * 0.5
	var half_d := view_size / (2.0 * maxf(sin(deg_to_rad(pitch_degrees)), 0.001))
	var map_half := map_size * 0.5
	var slack_scale := clampf((zoom - 1.0) / 0.25, 0.0, 1.0)
	var slack := Vector2(map_half.x * PAN_OVERSCROLL_X, map_half.y * PAN_OVERSCROLL_Z) * slack_scale
	var lim_x := map_half.x + slack.x - half_w
	var lim_z := map_half.y + slack.y - half_d
	return Vector2(
		_clamp_axis(candidate.x, map_center.x, half_w, map_half.x, slack.x, lim_x, zoom),
		_clamp_axis(candidate.y, map_center.y, half_d, map_half.y, slack.y, lim_z, zoom)
	)

func _clamp_axis(candidate: float, center: float, half_view: float, half_map: float, slack: float, limit: float, zoom: float) -> float:
	if limit > 0.0:
		return clampf(candidate, center - limit, center + limit)
	if zoom > 1.0001:
		# The map fits inside the viewport on this axis. Allow part of the water
		# margin (beyond the pan slack) so zoom-at-cursor / pinch can keep the
		# touched point fixed while the map is still fully visible.
		var margin := maxf(0.0, half_view - half_map - slack) * 0.55
		if margin > 0.0:
			return clampf(candidate, center - margin, center + margin)
	return center

## World-space ground point (x, z) under a viewport position, or the current
## focus when the ray misses the ground plane.
func ground_at_screen(screen_pos: Vector2) -> Vector2:
	var origin := project_ray_origin(screen_pos)
	var dir := project_ray_normal(screen_pos)
	if absf(dir.y) < 0.0001:
		return _focus
	var t := -origin.y / dir.y
	if t < 0.0:
		return _focus
	var hit := origin + dir * t
	return Vector2(hit.x, hit.z)

## Zoom by `factor` while keeping the ground under `screen_pos` in place.
## Returns true when the zoom actually changed.
func zoom_at_screen(factor: float, screen_pos: Vector2) -> bool:
	if factor <= 0.0 or is_nan(factor):
		return false
	var new_zoom := clampf(_zoom * factor, MIN_ZOOM, MAX_ZOOM)
	if is_equal_approx(new_zoom, _zoom):
		return false
	var ground := ground_at_screen(screen_pos)
	var old_zoom := _zoom
	_zoom = new_zoom
	var next_focus := ground - (ground - _focus) * (old_zoom / new_zoom)
	_focus = _clamp_focus(next_focus, _zoom)
	_apply_view()
	zoom_changed.emit(_zoom, MIN_ZOOM, MAX_ZOOM)
	return true

func zoom_in(anchor_screen: Vector2 = Vector2.INF) -> bool:
	return zoom_at_screen(ZOOM_BUTTON_FACTOR, _anchor_or_center(anchor_screen))

func zoom_out(anchor_screen: Vector2 = Vector2.INF) -> bool:
	return zoom_at_screen(1.0 / ZOOM_BUTTON_FACTOR, _anchor_or_center(anchor_screen))

func zoom_wheel(notches: float, anchor_screen: Vector2 = Vector2.INF) -> bool:
	if is_zero_approx(notches):
		return false
	return zoom_at_screen(pow(WHEEL_ZOOM_FACTOR, notches), _anchor_or_center(anchor_screen))

func _anchor_or_center(anchor_screen: Vector2) -> Vector2:
	return _viewport_size * 0.5 if anchor_screen == Vector2.INF else anchor_screen

## Move the camera so the world ground point `grab_world` sits under
## `screen_pos` (used by touch/mouse map dragging).
func pan_ground_to_screen(grab_world: Vector2, screen_pos: Vector2) -> void:
	var offset := ground_at_screen(screen_pos) - _focus
	_focus = _clamp_focus(grab_world - offset, _zoom)
	_apply_view()

## Back to the level's starting zoom/position.
func reset_view() -> void:
	_zoom = _default_zoom
	_focus = map_center
	_focus = _clamp_focus(_focus, _zoom)
	_apply_view()
	zoom_changed.emit(_zoom, MIN_ZOOM, MAX_ZOOM)
