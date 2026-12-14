class_name TowerSpawn
extends Resource
## One tower entry inside a LevelLayout: where it stands, who owns it at the
## start, and how many soldiers it starts with. Pure data; TowerManager turns
## these into live TowerData when the level loads.

## Unique within the level (the tutorial highlights tower 1).
@export var id: int = 1
## Matches TowerData.Owner: 0 Neutral, 1 Player, 2 Enemy, 3 Enemy2.
@export_enum("Neutral", "Player", "Enemy", "Enemy2") var owner_type: int = 0
## Map position in world units: x = left/right, y = top/bottom (world z).
@export var position: Vector2 = Vector2.ZERO
## Starting garrison. Enemy towers are overridden by the difficulty preset.
@export var soldiers: int = 5
