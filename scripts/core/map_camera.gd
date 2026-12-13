extends Camera3D
## Frames the full playfield edge-to-edge on any window aspect ratio.
##
## The camera is orthographic and tilted, so `size` is the vertical view
## height in world units and the map's depth is foreshortened on screen by
## sin(pitch). Fitting uses that projected depth instead of the raw 44x28
## footprint, which would leave large empty bands above and below the map.
## The camera re-fits on every viewport resize, so the whole map stays
## visible while the surrounding water fills the rest of the screen.

## Playfield footprint including the perimeter walls.
@export var map_size := Vector2(45.0, 29.0)
## World-space center of the playfield.
@export var map_center := Vector2.ZERO
@export var camera_height := 34.0
@export var pitch_degrees := 56.0
## Water margin kept around the walls so towers never touch the screen edge.
@export var padding := 0.6

func _ready() -> void:
	get_viewport().size_changed.connect(_fit_to_viewport)
	configure(map_size, map_center)

## Called by the level controller with the layout's map size so every level
## frames its own playfield.
func configure(new_map_size: Vector2, new_center: Vector2 = Vector2.ZERO) -> void:
	map_size = new_map_size
	map_center = new_center
	var pitch := deg_to_rad(pitch_degrees)
	position = Vector3(map_center.x, camera_height, map_center.y + camera_height / tan(pitch))
	_fit_to_viewport()

func _fit_to_viewport() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	var aspect := viewport_size.x / viewport_size.y
	var projected_depth := map_size.y * sin(deg_to_rad(pitch_degrees))
	var fit_height := projected_depth + padding * 2.0
	var fit_width := (map_size.x + padding * 2.0) / aspect
	size = maxf(fit_height, fit_width)
