class_name Difficulty
extends RefCounted
## Enemy difficulty presets. Kept in one place so the campaign screen, the
## level controller, and the AI all read the same values. Difficulty only
## affects the enemy side (starting soldiers, production multiplier, AI
## aggressiveness) — the player's rules never change.

enum Level { EASY = 0, NORMAL = 1, HARD = 2 }

const PRESETS := {
	Level.EASY: {
		"label": "Easy",
		"enemy_start_soldiers": 8,
		"enemy_production_multiplier": 1.0,
		"ai_interval": 6.0,
		"ai_min_force": 12,
		"ai_ratio": 1.8,
	},
	Level.NORMAL: {
		"label": "Normal",
		"enemy_start_soldiers": 12,
		"enemy_production_multiplier": 1.0,
		"ai_interval": 4.5,
		"ai_min_force": 9,
		"ai_ratio": 1.5,
	},
	Level.HARD: {
		"label": "Hard",
		"enemy_start_soldiers": 15,
		"enemy_production_multiplier": 1.0,
		"ai_interval": 3.5,
		"ai_min_force": 6,
		"ai_ratio": 1.2,
	},
}

static func get_preset(level: int) -> Dictionary:
	if PRESETS.has(level):
		return PRESETS[level]
	return PRESETS[Level.NORMAL]

static func label_for(level: int) -> String:
	return str(get_preset(level)["label"])

static func clamp_level(level: int) -> int:
	return clampi(level, Level.EASY, Level.HARD)
