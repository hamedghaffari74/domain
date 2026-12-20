class_name LevelLayout
extends Resource
## Data for one campaign level.
##
## Every level runs the same scene (scenes/levels/level.tscn) and shares all
## visuals (towers, cities, HUD, theme), so a level file is only a few KB no
## matter how many levels the campaign has.
##
## To add a level: duplicate resources/levels/level_01.tres as the next free
## number (level_02.tres, level_03.tres ... no gaps) and edit its towers.
## CampaignManager discovers it automatically; no code or menu change.

## Level objective. CONQUEST = capture every tower; CROWN_HUNT = capture and
## hold the designated Crown Tower for `crown_hold_seconds`; IRONWALL_SIEGE =
## break through layered walls and hold the enemy Citadel (while defending
## your own Camp Keep) for `citadel_hold_seconds`.
enum Objective { CONQUEST, CROWN_HUNT, IRONWALL_SIEGE }

## Playable ground size in world units (x = width, y = depth). Walls, water,
## camera framing, territory bounds and scenery all follow this value.
@export var map_size: Vector2 = Vector2(44, 28)
## TowerSpawn resources. Ids must be unique within the level.
@export var towers: Array = []
## Blocking wall segments (WallSegment). Soldiers cannot be dispatched across
## these walls; routes must go around them via other towers.
@export var walls: Array = []
## Objective type (defaults to CONQUEST for all existing campaign levels).
@export var objective: Objective = Objective.CONQUEST
## Crown Hunt: id of the tower to capture and hold (-1 outside Crown Hunt).
@export var crown_tower_id: int = -1
## Crown Hunt: seconds the player must hold the crown continuously to win.
@export var crown_hold_seconds: float = 15.0
## Ironwall Siege: enemy Citadel tower id (capture + hold to win).
@export var citadel_tower_id: int = -1
## Ironwall Siege: player Camp Keep tower id (defend it; enemy holding it wins).
@export var camp_tower_id: int = -1
## Ironwall Siege: seconds either side must hold the opposing base to win.
@export var citadel_hold_seconds: float = 9.0
## Ironwall Siege: optional display names for wall layers, indexed from 1
## (player side) to N (enemy side). Empty = generated names.
@export var siege_layer_names: PackedStringArray = PackedStringArray()
## Optional GameConfig balance override for this level. Empty = the shared
## resources/configs/game_config.tres.
@export var config: Resource
## Name and short description shown on the campaign map (optional; an
## empty name shows as "Level N").
@export var display_name: String = ""
@export_multiline var description: String = ""
## Show the onboarding tutorial (normally only Level 1).
@export var show_tutorial: bool = false
## Seed and amount of decorative trees/rocks.
@export var scenery_seed: int = 20241207
@export var scenery_count: int = 90
## Optional reward overrides [Easy, Normal, Hard]. Empty or values <= 0 use
## the central table in resources/configs/campaign_rewards.tres.
@export var reward_coins: PackedInt32Array = PackedInt32Array()
@export var reward_gems: PackedInt32Array = PackedInt32Array()

func is_crown_hunt() -> bool:
	return objective == Objective.CROWN_HUNT

func is_ironwall_siege() -> bool:
	return objective == Objective.IRONWALL_SIEGE
