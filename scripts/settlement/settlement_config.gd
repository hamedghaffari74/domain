extends RefCounted
## Central balancing data for the settlement system.
##
## Everything that designers tune lives here: the five building types, the
## three-level income/upgrade curves, plot layouts for every village and the
## offline-income cap. SettlementManager stores only ids/levels; the view and
## the panels read names, prices and descriptions from this file, so adding a
## building or a village never touches UI or save code.
##
## The save file never stores this data. It stores village progress keyed by
## the stable ids below, so re-balancing costs or moving plots keeps existing
## saves valid.

const SAVE_KEY := "settlement"
const SAVE_VERSION := 1
## Offline income never counts more than eight hours, even if the device was
## away for weeks (or its clock jumped forward).
const OFFLINE_CAP_SECONDS := 8 * 3600

## Income multiplier by level: level 2 triples the base, level 3 pays seven
## times the base. Upgrade cost multipliers are relative to the build cost:
## reaching level 2 costs 1.9x, reaching level 3 costs 3.6x.
const LEVEL_MULTIPLIERS: Array[float] = [1.0, 3.0, 7.0]
const UPGRADE_COST_MULTIPLIERS: Array[float] = [1.9, 3.6]
const MAX_LEVEL := 3
const MIN_LEVEL := 1

const BUILDING_ORDER: Array[String] = ["house", "farm", "warehouse", "windmill", "workshop"]

## Build cost and level-1 income (coins per hour) per building.
const BUILDINGS := {
	"house": {
		"name": "House",
		"blurb": "A warm home for a growing family.",
		"cost": 500,
		"income": 10,
	},
	"farm": {
		"name": "Farm",
		"blurb": "Golden wheat and fresh produce.",
		"cost": 1000,
		"income": 20,
	},
	"warehouse": {
		"name": "Warehouse",
		"blurb": "Stores goods and keeps trade moving.",
		"cost": 2000,
		"income": 35,
	},
	"windmill": {
		"name": "Windmill",
		"blurb": "Grinds grain for the whole valley.",
		"cost": 4000,
		"income": 65,
	},
	"workshop": {
		"name": "Workshop",
		"blurb": "Crafts tools, carts and fine wares.",
		"cost": 6000,
		"income": 90,
	},
}

## World size of the settlement view; all plot rectangles below use it.
const WORLD_SIZE := Vector2(1280.0, 720.0)
## Fenced area reserved for a future district inside Riverbend.
const RIVERBEND_FUTURE_RECT := Rect2(1006.0, 240.0, 178.0, 126.0)

## Every playable village and its plots. A plot with cost 0 starts unlocked;
## a positive cost is a one-time coin purchase. Rectangles must not overlap
## (checked by the settlement test suite). Future villages keep an empty plot
## list until they are implemented.
const VILLAGES := {
	"riverbend": {
		"name": "Riverbend",
		"tagline": "A quiet village by the water",
		"future": false,
		"unlock_text": "",
		"plots": [
			{"id": 0, "name": "Meadow Plot", "rect": Rect2(95.0, 150.0, 205.0, 150.0), "cost": 0},
			{"id": 1, "name": "Pondside Plot", "rect": Rect2(95.0, 415.0, 205.0, 150.0), "cost": 0},
			{"id": 2, "name": "North Green", "rect": Rect2(330.0, 140.0, 200.0, 145.0), "cost": 0},
			{"id": 3, "name": "East Green", "rect": Rect2(750.0, 140.0, 200.0, 145.0), "cost": 0},
			{"id": 4, "name": "Orchard Plot", "rect": Rect2(980.0, 415.0, 205.0, 150.0), "cost": 0},
			{"id": 5, "name": "South Field", "rect": Rect2(750.0, 480.0, 200.0, 150.0), "cost": 1000},
			{"id": 6, "name": "Hill Plot", "rect": Rect2(330.0, 480.0, 200.0, 150.0), "cost": 2000},
		],
	},
	"highland": {
		"name": "Highland Village",
		"tagline": "Beyond the northern pass",
		"future": true,
		"unlock_text": "A future village: it will have its own plots and buildings, while coins stay shared.",
		"plots": [],
	},
}

const DEFAULT_VILLAGE := "riverbend"

static func village_ids() -> Array[String]:
	var ids: Array[String] = []
	for key in VILLAGES.keys():
		ids.append(str(key))
	return ids

static func has_village(village_id: String) -> bool:
	return VILLAGES.has(village_id)

## Village metadata (name, tagline, future flag, plots) or {} if unknown.
static func village(village_id: String) -> Dictionary:
	var value: Variant = VILLAGES.get(village_id, null)
	if typeof(value) != TYPE_DICTIONARY:
		return {}
	return (value as Dictionary).duplicate(true)

static func village_name(village_id: String) -> String:
	var info := village(village_id)
	return str(info.get("name", "Village"))

static func is_future_village(village_id: String) -> bool:
	var info := village(village_id)
	return bool(info.get("future", false))

## All plot definitions for a village, deep-copied.
static func plots(village_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var info := village(village_id)
	var raw: Variant = info.get("plots", [])
	if typeof(raw) != TYPE_ARRAY:
		return result
	for item in (raw as Array):
		if typeof(item) == TYPE_DICTIONARY:
			result.append((item as Dictionary).duplicate(true))
	return result

static func plot_count(village_id: String) -> int:
	return plots(village_id).size()

## Plot definition by stable id, or {} when the village has no such plot.
static func plot(village_id: String, plot_id: int) -> Dictionary:
	for item in plots(village_id):
		if int(item.get("id", -1)) == plot_id:
			return item
	return {}

static func plot_cost(village_id: String, plot_id: int) -> int:
	var info := plot(village_id, plot_id)
	return maxi(0, int(info.get("cost", 0)))

static func unlocked_by_default(plot_info: Dictionary) -> bool:
	return int(plot_info.get("cost", 0)) <= 0

## Building definition, or {} for an unknown id.
static func building(building_id: String) -> Dictionary:
	var value: Variant = BUILDINGS.get(building_id, null)
	if typeof(value) != TYPE_DICTIONARY:
		return {}
	return (value as Dictionary).duplicate(true)

static func has_building(building_id: String) -> bool:
	return BUILDINGS.has(building_id)

static func building_name(building_id: String) -> String:
	var info := building(building_id)
	return str(info.get("name", building_id.capitalize()))

static func building_blurb(building_id: String) -> String:
	var info := building(building_id)
	return str(info.get("blurb", ""))

static func build_cost(building_id: String) -> int:
	var info := building(building_id)
	return maxi(0, int(info.get("cost", 0)))

## Income in coins per hour at a 1-based level.
static func income_at(building_id: String, level: int) -> int:
	var info := building(building_id)
	if info.is_empty():
		return 0
	var lvl := clampi(level, MIN_LEVEL, MAX_LEVEL)
	var base := maxi(0, int(info.get("income", 0)))
	var mult: float = LEVEL_MULTIPLIERS[lvl - 1]
	return roundi(float(base) * mult)

## Cost to upgrade a building from `level` to `level + 1`, or -1 at max level.
static func upgrade_cost(building_id: String, level: int) -> int:
	if not has_building(building_id) or level < MIN_LEVEL or level >= MAX_LEVEL:
		return -1
	var mult: float = UPGRADE_COST_MULTIPLIERS[level - 1]
	return roundi(float(build_cost(building_id)) * mult)

## Hourly income of one saved plot entry ({building, level}); 0 when empty.
static func entry_income(entry: Dictionary) -> int:
	var building_id := str(entry.get("building", ""))
	if building_id.is_empty():
		return 0
	return income_at(building_id, int(entry.get("level", 1)))

## Hourly income of a whole plots dictionary (plot id -> entry).
static func plots_income(plots_dict: Dictionary) -> int:
	var total := 0
	for key in plots_dict.keys():
		var value: Variant = plots_dict[key]
		if typeof(value) == TYPE_DICTIONARY:
			total += entry_income(value as Dictionary)
	return total

static func format_coins(amount: int) -> String:
	return str(amount)

## "3h 12m", "45m", "less than a minute" for the welcome-back popup.
static func format_duration(seconds: int) -> String:
	var s := maxi(0, seconds)
	if s < 60:
		return "less than a minute"
	var minutes := int(s / 60)
	if minutes < 60:
		return "%dm" % minutes
	var hours := int(minutes / 60)
	var rest := minutes % 60
	if rest == 0:
		return "%dh" % hours
	return "%dh %dm" % [hours, rest]

## The future-village teaser line shown by the settlement screen.
static func future_village_text() -> String:
	for id in village_ids():
		if is_future_village(id):
			return "%s - coming in a future update" % village_name(id)
	return "More villages are coming in a future update."
