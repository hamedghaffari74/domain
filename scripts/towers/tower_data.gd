class_name TowerData
extends Resource
## Static definition + live mutable state for a single tower on the game
## map. TowerManager owns instances of this resource; the visual TowerView
## only ever reads it through setup()/update calls the level controller
## gives it, and never mutates it directly (requirement: tower data stays
## separate from tower visuals). Mirrors the LevelData/CampaignManager
## split from Phase 1.

## ENEMY2 is a second, independent enemy faction (levels 7+). It is hostile
## to the player AND to ENEMY (free-for-all). Values 0..2 are unchanged so
## existing level resources stay valid.
enum Owner { NEUTRAL, PLAYER, ENEMY, ENEMY2 }
## Ironwall Siege tower role. Values match TowerSpawn.role.
## 5/6/7 are neutral Royal Relic towers (Vault / War Drum / Signal Spire)
## that grant the player a powerful army-wide buff when captured. 8 is a
## Gold Mine: its owner earns 0.1 battle gold/s per stationed soldier.
## 9 is the rival warlord's War Camp (ENEMY2's three-way seat).
enum Role { NORMAL, GATE, WALL_TOWER, CITADEL, CAMP, VAULT, DRUM, SIGNAL, GOLD_MINE, WAR_CAMP }

@export var id: int = 0
@export var owner_type: Owner = Owner.NEUTRAL
## Ironwall Siege role (NORMAL outside that mode) and wall layer index.
@export var role: int = Role.NORMAL
@export var layer_index: int = 0
## Fixed world position on the map. Kept as data (not baked into a scene
## transform); it comes from the level's LevelLayout (TowerSpawn.position).
@export var world_position: Vector3 = Vector3.ZERO
@export var soldier_count: int = 0
## Capacity before territory bonuses are applied.
@export var base_capacity: int = 20
## Runtime capacity after territory bonuses (Phase 5).
@export var max_capacity: int = 20
## Soldiers produced per second by an owned tower. Neutral towers never
## produce soldiers.
@export var production_rate: float = 1.0
## Fractional production carried between production ticks (runtime only).
@export var production_accum: float = 0.0
