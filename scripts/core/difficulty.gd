class_name Difficulty
extends RefCounted
## Enemy difficulty presets. Kept in one place so the campaign map, the level
## controller, the AI and the progress save all read the same values.
## Difficulty only affects the enemy side (starting soldiers, production
## multiplier, AI aggressiveness); the player's rules never change.
##
## "key" is the stable save-file key for per-difficulty progress, "medal" is
## the medal a victory on that difficulty awards.

enum Level { EASY = 0, NORMAL = 1, HARD = 2 }

const COUNT := 3

const PRESETS := {
	Level.EASY: {
		"label": "Easy",
		"key": "easy",
		"medal": "Bronze",
		"enemy_start_soldiers": 10,
		"enemy_production_multiplier": 1.0,
		"ai_interval": 4.5,
		"ai_min_force": 5,
		"ai_ratio": 1.35,
	},
	Level.NORMAL: {
		"label": "Normal",
		"key": "normal",
		"medal": "Silver",
		"enemy_start_soldiers": 13,
		"enemy_production_multiplier": 1.0,
		"ai_interval": 4.0,
		"ai_min_force": 7,
		"ai_ratio": 1.35,
	},
	Level.HARD: {
		"label": "Hard",
		"key": "hard",
		"medal": "Gold",
		"enemy_start_soldiers": 14,
		"enemy_production_multiplier": 1.0,
		"ai_interval": 3.8,
		"ai_min_force": 7,
		"ai_ratio": 1.25,
	},
}

static func get_preset(level: int) -> Dictionary:
	if PRESETS.has(level):
		return PRESETS[level]
	return PRESETS[Level.NORMAL]

static func label_for(level: int) -> String:
	return str(get_preset(level)["label"])

## Save-file key: "easy", "normal" or "hard".
static func key_for(level: int) -> String:
	return str(get_preset(level)["key"])

## Medal name: "Bronze", "Silver" or "Gold".
static func medal_for(level: int) -> String:
	return str(get_preset(level)["medal"])

static func clamp_level(level: int) -> int:
	return clampi(level, Level.EASY, Level.HARD)
