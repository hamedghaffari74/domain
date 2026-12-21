class_name GameConfig
extends Resource
## Central balancing data for the game. Gameplay scripts read values from
## this resource instead of hardcoding numbers, so tuning the game never
## requires touching logic code. Level scenes inject a GameConfig instance
## (resources/configs/game_config.tres); if none is assigned, the owner
## script falls back to a default instance with these same values.

@export var base_capacity: int = 20
## Soldiers produced per second by owned towers.
@export var production_rate: float = 1.0
## Production is applied in steps of this many seconds. A shorter interval
## fills soldiers smoothly one-by-one instead of adding several per second.
@export var production_tick_interval: float = 1.0
@export var player_start_soldiers: int = 15
@export var enemy_start_soldiers: int = 15

## Territory capacity formula (Phase 5):
## capacity = base_capacity + floor(owner_area / area_per_capacity_bonus) * capacity_bonus
@export var area_per_capacity_bonus: float = 100.0
@export var capacity_bonus: int = 5

## Territory production formula (visual/population update):
## rate = production_rate + floor(owner_area / area_per_production_bonus) * production_bonus
## Grows far slower than capacity on purpose (0.05/100 area vs 5/100 area).
@export var area_per_production_bonus: float = 100.0
@export var production_bonus: float = 0.05

@export var soldier_speed: float = 6.5
## Seconds between two soldiers leaving the source tower.
@export var soldier_spawn_interval: float = 0.08

@export var ai_decision_interval: float = 4.0
@export var ai_min_attack_force: int = 6
@export var ai_attack_ratio: float = 1.25
