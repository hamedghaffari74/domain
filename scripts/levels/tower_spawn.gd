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
## Ironwall Siege tower role. Values match TowerData.Role.
## 0 Normal, 1 Gate keep, 2 Wall/flank tower, 3 Citadel (enemy base), 4 Camp
## (player base), 5 Vault relic, 6 War Drum relic, 7 Signal Spire relic,
## 8 Gold Mine (earns battle gold for its owner), 9 War Camp (rival AI base).
@export_enum("Normal", "Gate", "Wall", "Citadel", "Camp", "Vault", "Drum", "Signal", "Gold Mine", "War Camp") var role: int = 0
## Ironwall Siege layer (0 = player camp, 1..N = wall layers, N+1 = enemy citadel).
@export var layer_index: int = 0
## Optional starting capacity override (0 = use the shared GameConfig base
## capacity). Used by heavy neutral gate keeps so their garrison can exceed
## the normal 20-soldier cap.
@export var capacity: int = 0
