extends RefCounted
## Catalog for the five permanent Royal Buildings bought and upgraded on the
## campaign map (levels 1..10). The list UI and the in-level systems all read
## costs/effects from here so balancing never needs to touch logic code.

const MAX_LEVEL := 10
const PERCENT_PER_LEVEL := 5
## Seconds between Ballista Keep strikes against one enemy tower.
const STRIKE_INTERVAL := 6.0

const ID_BARRACKS := "barracks"
const ID_BALLISTA := "ballista"
const ID_MINT := "mint"
const ID_WORKSHOP := "workshop"
const ID_CITADEL := "citadel"

const ORDER: Array[String] = [ID_BARRACKS, ID_BALLISTA, ID_MINT, ID_WORKSHOP, ID_CITADEL]

const BUILDINGS := {
	ID_BARRACKS: {
		"name": "Barracks",
		"tagline": "Drill yard",
		"description": "Trains every garrison faster.",
		"buy_cost": 350,
		"upgrade_base": 90,
		"upgrade_step": 35,
		"accent": Color(0.78, 0.26, 0.2),
	},
	ID_BALLISTA: {
		"name": "Ballista Keep",
		"tagline": "Watchtower",
		"description": "Looses a heavy bolt at the strongest enemy tower.",
		"buy_cost": 500,
		"upgrade_base": 120,
		"upgrade_step": 45,
		"accent": Color(0.26, 0.48, 0.78),
	},
	ID_MINT: {
		"name": "Royal Mint",
		"tagline": "Treasury",
		"description": "Turns village trade into extra coins.",
		"buy_cost": 400,
		"upgrade_base": 100,
		"upgrade_step": 40,
		"accent": Color(0.86, 0.62, 0.16),
	},
	ID_WORKSHOP: {
		"name": "Siege Workshop",
		"tagline": "March camp",
		"description": "Builds faster carts for your marching armies.",
		"buy_cost": 450,
		"upgrade_base": 110,
		"upgrade_step": 40,
		"accent": Color(0.84, 0.45, 0.16),
	},
	ID_CITADEL: {
		"name": "Citadel",
		"tagline": "Royal fortress",
		"description": "Reinforces every owned tower with more room.",
		"buy_cost": 550,
		"upgrade_base": 130,
		"upgrade_step": 50,
		"accent": Color(0.46, 0.32, 0.72),
	},
}

static func has_id(id: String) -> bool:
	return BUILDINGS.has(id)

static func get_def(id: String) -> Dictionary:
	var value: Variant = BUILDINGS.get(id, null)
	if typeof(value) != TYPE_DICTIONARY:
		return {}
	return value as Dictionary

static func display_name(id: String) -> String:
	return str(get_def(id).get("name", id))

static func get_tagline(id: String) -> String:
	return str(get_def(id).get("tagline", ""))

static func get_description(id: String) -> String:
	return str(get_def(id).get("description", ""))

static func get_accent(id: String) -> Color:
	var value: Variant = get_def(id).get("accent", Color(0.6, 0.4, 0.2))
	return value as Color

## Cost to buy at level 0 or upgrade from `current_level` to the next level.
## Returns -1 at max level (or for an unknown id).
static func cost_for_next_level(id: String, current_level: int) -> int:
	var def: Dictionary = get_def(id)
	if def.is_empty():
		return -1
	var level: int = clampi(current_level, 0, MAX_LEVEL)
	if level >= MAX_LEVEL:
		return -1
	if level <= 0:
		return int(def.get("buy_cost", 0))
	return int(def.get("upgrade_base", 0)) + (level - 1) * int(def.get("upgrade_step", 0))

## Concrete bonus value shown in the list and used by gameplay systems.
static func effect_value(id: String, level: int) -> int:
	var lvl: int = clampi(level, 0, MAX_LEVEL)
	match id:
		ID_BARRACKS, ID_MINT, ID_WORKSHOP:
			return PERCENT_PER_LEVEL * lvl
		ID_BALLISTA:
			return lvl
		ID_CITADEL:
			return lvl
	return 0

static func effect_text(id: String, level: int) -> String:
	var lvl: int = maxi(clampi(level, 0, MAX_LEVEL), 1)
	match id:
		ID_BARRACKS:
			return "Soldier production +%d%%" % effect_value(id, lvl)
		ID_BALLISTA:
			return "Strikes the strongest tower every %ds for %d soldiers (%d in Ironwall)" % [int(STRIKE_INTERVAL), effect_value(id, lvl), effect_value(id, lvl) * 10]
		ID_MINT:
			return "Village income +%d%% - and +%d%% Ironwall victory coins" % [effect_value(id, lvl), effect_value(id, lvl)]
		ID_WORKSHOP:
			return "Army march speed +%d%%" % effect_value(id, lvl)
		ID_CITADEL:
			return "Tower capacity +%d (+%d in Ironwall)" % [effect_value(id, lvl), effect_value(id, lvl) * 10]
	return ""
