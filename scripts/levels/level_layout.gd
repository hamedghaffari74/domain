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

## Playable ground size in world units (x = width, y = depth). Walls, water,
## camera framing, territory bounds and scenery all follow this value.
@export var map_size: Vector2 = Vector2(44, 28)
## TowerSpawn resources. Ids must be unique within the level.
@export var towers: Array = []
## Optional GameConfig balance override for this level. Empty = the shared
## resources/configs/game_config.tres.
@export var config: Resource
## Show the onboarding tutorial (normally only Level 1).
@export var show_tutorial: bool = false
## Seed and amount of decorative trees/rocks.
@export var scenery_seed: int = 20241207
@export var scenery_count: int = 90
