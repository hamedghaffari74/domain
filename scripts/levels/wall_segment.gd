class_name WallSegment
extends Resource
## One blocking wall on the battlefield. Soldiers cannot be dispatched across
## it (the straight source->target line is blocked), so players must route
## armies around the pillars/gates by capturing nearby towers.
##
## Coordinates are in map/world XZ space (x = left/right, y = top/bottom =
## world z), the same coordinate system as TowerSpawn.position.

## Start point of the wall in map units.
@export var start: Vector2 = Vector2.ZERO
## End point of the wall in map units.
@export var end: Vector2 = Vector2.ZERO
## Ironwall Siege layer index (1..N; 0 outside that mode). Used by the HUD
## layer tracker and by the siege AI to plan breaches in order.
@export var layer_index: int = 0
