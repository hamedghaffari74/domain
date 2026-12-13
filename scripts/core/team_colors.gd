extends RefCounted
## Single source of truth for team colors.
##
## Towers, city buildings, territory fills, soldiers and the HUD all read
## their team colors from here, so changing red/blue/gray for the whole game
## (every level) means editing only this file.

const TowerData := preload("res://scripts/towers/tower_data.gd")

## Base team colors (tower body, flag, city tint, HUD accents).
const PLAYER := Color(0.85, 0.18, 0.18)
const ENEMY := Color(0.18, 0.42, 0.9)
const NEUTRAL := Color(0.56, 0.57, 0.6)

## Moving soldier units.
const PLAYER_SOLDIER := Color(0.9, 0.22, 0.2)
const ENEMY_SOLDIER := Color(0.2, 0.45, 0.95)
const NEUTRAL_SOLDIER := Color(0.6, 0.6, 0.62)

## Translucent territory (city region) fills.
const PLAYER_TERRITORY := Color(0.95, 0.27, 0.22, 0.4)
const ENEMY_TERRITORY := Color(0.24, 0.5, 0.98, 0.4)
const NEUTRAL_TERRITORY := Color(0.62, 0.64, 0.68, 0.22)

static func for_owner(owner_type: int) -> Color:
	match owner_type:
		TowerData.Owner.PLAYER:
			return PLAYER
		TowerData.Owner.ENEMY:
			return ENEMY
	return NEUTRAL

static func soldier_for_owner(owner_type: int) -> Color:
	match owner_type:
		TowerData.Owner.PLAYER:
			return PLAYER_SOLDIER
		TowerData.Owner.ENEMY:
			return ENEMY_SOLDIER
	return NEUTRAL_SOLDIER

static func territory_for_owner(owner_type: int) -> Color:
	match owner_type:
		TowerData.Owner.PLAYER:
			return PLAYER_TERRITORY
		TowerData.Owner.ENEMY:
			return ENEMY_TERRITORY
	return NEUTRAL_TERRITORY
