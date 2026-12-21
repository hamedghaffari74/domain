extends RefCounted
## Ironwall Siege per-tower abilities. Bought and upgraded for any owned tower
## in an Ironwall stage. Each mode has five levels and fires on a shared 3s
## cadence (Capacity is passive). Purchases use battle gold first, then the
## player's wallet coins as a fallback; AI towers use AI battle gold only.

const MAX_LEVEL := 5
const TICK_INTERVAL := 3.0

const ID_VOLLY := "volley"
const ID_REINFORCE := "reinforce"
const ID_CAPACITY := "capacity"
const ORDER: Array[String] = [ID_VOLLY, ID_REINFORCE, ID_CAPACITY]

## Cost to go from level index -> index + 1 (unlock at index 0 costs 25).
const LEVEL_COSTS: Array[int] = [25, 25, 35, 45, 60]

## Each Arrow Volley arrow deals this many soldiers of damage.
const ARROW_DAMAGE := 5
## Reinforce sends 2 free soldiers per ability level (2..10 at Lv 5).
const TROOPS_PER_LEVEL := 2
## Capacity raises one tower's storage limit by 20 per level (+100 at Lv 5).
const CAPACITY_PER_LEVEL := 20
## Gold Mine income: every stationed soldier yields 0.1 gold per second.
const GOLD_PER_SOLDIER_PER_SECOND := 0.1

const DEFS := {
	ID_VOLLY: {
		"name": "Arrow Volley",
		"accent": Color(0.96, 0.44, 0.26),
	},
	ID_REINFORCE: {
		"name": "Reinforce",
		"accent": Color(0.36, 0.74, 1.0),
	},
	ID_CAPACITY: {
		"name": "Capacity",
		"accent": Color(1.0, 0.82, 0.34),
	},
}

static func has_id(id: String) -> bool:
	return DEFS.has(id)

static func display_name(id: String) -> String:
	var def: Dictionary = DEFS.get(id, {})
	return str(def.get("name", id))

static func get_accent(id: String) -> Color:
	var def: Dictionary = DEFS.get(id, {})
	var value: Variant = def.get("accent", Color(0.86, 0.68, 0.38))
	return value as Color

## Cost for the next level, or -1 at max level / unknown id.
static func cost_for_next_level(current_level: int) -> int:
	var lv: int = clampi(current_level, 0, MAX_LEVEL)
	if lv >= MAX_LEVEL:
		return -1
	return int(LEVEL_COSTS[lv])

static func arrows_for_level(level: int) -> int:
	return clampi(level, 0, MAX_LEVEL)

static func troops_for_level(level: int) -> int:
	return clampi(level, 0, MAX_LEVEL) * TROOPS_PER_LEVEL

static func capacity_bonus_for_level(level: int) -> int:
	return clampi(level, 0, MAX_LEVEL) * CAPACITY_PER_LEVEL

## Human-readable current/buy description. Lines are kept short so the panel
## can size itself deterministically without wrapping surprises.
static func effect_text(id: String, level: int) -> String:
	var lv: int = clampi(level, 0, MAX_LEVEL)
	var every := "%ds" % int(TICK_INTERVAL)
	if id == ID_VOLLY:
		if lv <= 0:
			return "Every %s: 1 arrow (%d dmg) at strongest enemy/neutral towers\nLevel 5 fires 5 arrows per volley" % [every, ARROW_DAMAGE]
		return "Every %s: %d arrow%s (%d dmg each) at strongest enemy/neutral towers\nFires without using this tower's soldiers" % [every, lv, "" if lv == 1 else "s", ARROW_DAMAGE]
	if id == ID_REINFORCE:
		if lv <= 0:
			return "Every %s: sends 2 free troops to weakest reachable ally tower\nLevel 5 sends 10; this tower keeps its garrison" % every
		return "Every %s: sends %d free troops to weakest reachable ally tower\nThis tower keeps its full garrison (no soldiers used)" % [every, troops_for_level(lv)]
	# Capacity
	if lv <= 0:
		return "Adds +%d storage capacity to THIS tower per level (up to +%d).\nDefault capacity stays standard; gold upgrades raise it." % [CAPACITY_PER_LEVEL, CAPACITY_PER_LEVEL * MAX_LEVEL]
	return "This tower's storage limit +%d (stacked on its standard capacity).\nA Gold Mine stores more troops and earns more gold." % capacity_bonus_for_level(lv)
