extends RefCounted
## Shop catalog of player looks (team colors and simple patterns).
## Pure data + lookups; ownership/equip state lives in CampaignManager and
## the visuals are applied through TeamColors.set_player_look().
##
## Types:
##   "color"    solid team color          (one shared "color" slot)
##   "two_tone" primary + secondary color (same "color" slot)
##   "pattern"  simple texture drawn with the equipped colors (own slot)
##   "tower"    3D tower model for player towers (own slot; models are built
##              in scripts/towers/tower_skins.gd)
##   "unit"     troop skin for the player's moving soldiers (own slot; models
##              are built in scripts/soldiers/soldier_skins.gd)
##
## To add an item: append a Dictionary to ITEMS with a unique id. Avoid
## blue / purple / gray so the player never looks like an enemy or neutral.

const DEFAULT_COLOR := "red"
const DEFAULT_PATTERN := "none"
const DEFAULT_TOWER := "classic"
const DEFAULT_UNIT := "footman"
const COLOR_PRICE := 100
const TOWER_PRICE := 1000

const TYPE_COLOR := "color"
const TYPE_TWO_TONE := "two_tone"
const TYPE_PATTERN := "pattern"
const TYPE_TOWER := "tower"
const TYPE_UNIT := "unit"

const ITEMS := [
	# --- Default (free) ---------------------------------------------------
	{"id": "red", "type": "color", "name": "Classic Red", "price": 0, "primary": Color(0.85, 0.18, 0.18), "secondary": Color(0.85, 0.18, 0.18)},
	# --- 20 solid colors ---------------------------------------------------
	{"id": "maroon", "type": "color", "name": "Maroon", "price": 100, "primary": Color(0.5, 0.1, 0.14), "secondary": Color(0.5, 0.1, 0.14)},
	{"id": "coral", "type": "color", "name": "Coral", "price": 100, "primary": Color(1.0, 0.5, 0.4), "secondary": Color(1.0, 0.5, 0.4)},
	{"id": "peach", "type": "color", "name": "Peach", "price": 100, "primary": Color(1.0, 0.72, 0.55), "secondary": Color(1.0, 0.72, 0.55)},
	{"id": "orange", "type": "color", "name": "Orange", "price": 100, "primary": Color(0.98, 0.55, 0.12), "secondary": Color(0.98, 0.55, 0.12)},
	{"id": "gold", "type": "color", "name": "Gold", "price": 100, "primary": Color(0.95, 0.76, 0.15), "secondary": Color(0.95, 0.76, 0.15)},
	{"id": "lemon", "type": "color", "name": "Lemon", "price": 100, "primary": Color(0.98, 0.92, 0.3), "secondary": Color(0.98, 0.92, 0.3)},
	{"id": "olive", "type": "color", "name": "Olive", "price": 100, "primary": Color(0.5, 0.52, 0.18), "secondary": Color(0.5, 0.52, 0.18)},
	{"id": "lime", "type": "color", "name": "Lime", "price": 100, "primary": Color(0.6, 0.88, 0.2), "secondary": Color(0.6, 0.88, 0.2)},
	{"id": "green", "type": "color", "name": "Green", "price": 100, "primary": Color(0.2, 0.7, 0.28), "secondary": Color(0.2, 0.7, 0.28)},
	{"id": "forest", "type": "color", "name": "Forest", "price": 100, "primary": Color(0.12, 0.42, 0.2), "secondary": Color(0.12, 0.42, 0.2)},
	{"id": "mint", "type": "color", "name": "Mint", "price": 100, "primary": Color(0.55, 0.92, 0.7), "secondary": Color(0.55, 0.92, 0.7)},
	{"id": "teal", "type": "color", "name": "Teal", "price": 100, "primary": Color(0.1, 0.55, 0.5), "secondary": Color(0.1, 0.55, 0.5)},
	{"id": "turquoise", "type": "color", "name": "Turquoise", "price": 100, "primary": Color(0.2, 0.82, 0.72), "secondary": Color(0.2, 0.82, 0.72)},
	{"id": "pink", "type": "color", "name": "Pink", "price": 100, "primary": Color(1.0, 0.6, 0.75), "secondary": Color(1.0, 0.6, 0.75)},
	{"id": "fuchsia", "type": "color", "name": "Fuchsia", "price": 100, "primary": Color(0.9, 0.2, 0.65), "secondary": Color(0.9, 0.2, 0.65)},
	{"id": "rose", "type": "color", "name": "Rose", "price": 100, "primary": Color(0.85, 0.35, 0.45), "secondary": Color(0.85, 0.35, 0.45)},
	{"id": "brown", "type": "color", "name": "Brown", "price": 100, "primary": Color(0.5, 0.32, 0.18), "secondary": Color(0.5, 0.32, 0.18)},
	{"id": "sand", "type": "color", "name": "Sand", "price": 100, "primary": Color(0.86, 0.76, 0.52), "secondary": Color(0.86, 0.76, 0.52)},
	{"id": "charcoal", "type": "color", "name": "Charcoal", "price": 100, "primary": Color(0.16, 0.15, 0.14), "secondary": Color(0.16, 0.15, 0.14)},
	{"id": "ivory", "type": "color", "name": "Ivory", "price": 100, "primary": Color(0.97, 0.95, 0.86), "secondary": Color(0.97, 0.95, 0.86)},
	# --- 10 two-tone colors ------------------------------------------------
	{"id": "fire", "type": "two_tone", "name": "Fire", "price": 100, "primary": Color(0.86, 0.16, 0.1), "secondary": Color(1.0, 0.75, 0.15)},
	{"id": "royal", "type": "two_tone", "name": "Royal", "price": 100, "primary": Color(0.5, 0.1, 0.14), "secondary": Color(0.95, 0.76, 0.15)},
	{"id": "jungle", "type": "two_tone", "name": "Jungle", "price": 100, "primary": Color(0.2, 0.62, 0.25), "secondary": Color(0.45, 0.28, 0.14)},
	{"id": "panda", "type": "two_tone", "name": "Panda", "price": 100, "primary": Color(0.96, 0.96, 0.94), "secondary": Color(0.12, 0.12, 0.12)},
	{"id": "bee", "type": "two_tone", "name": "Bee", "price": 100, "primary": Color(0.98, 0.82, 0.15), "secondary": Color(0.12, 0.1, 0.08)},
	{"id": "candy", "type": "two_tone", "name": "Candy", "price": 100, "primary": Color(1.0, 0.55, 0.72), "secondary": Color(0.98, 0.97, 0.95)},
	{"id": "desert", "type": "two_tone", "name": "Desert", "price": 100, "primary": Color(0.86, 0.74, 0.48), "secondary": Color(0.55, 0.33, 0.16)},
	{"id": "sunset", "type": "two_tone", "name": "Sunset", "price": 100, "primary": Color(0.98, 0.52, 0.15), "secondary": Color(0.92, 0.3, 0.55)},
	{"id": "watermelon", "type": "two_tone", "name": "Watermelon", "price": 100, "primary": Color(0.92, 0.25, 0.3), "secondary": Color(0.2, 0.62, 0.28)},
	{"id": "lagoon", "type": "two_tone", "name": "Lagoon", "price": 100, "primary": Color(0.1, 0.6, 0.55), "secondary": Color(0.9, 0.82, 0.58)},
	# --- Patterns (more expensive) -----------------------------------------
	{"id": "none", "type": "pattern", "name": "Plain", "price": 0},
	{"id": "stripes", "type": "pattern", "name": "Stripes", "price": 300},
	{"id": "checker", "type": "pattern", "name": "Checker", "price": 350},
	{"id": "dots", "type": "pattern", "name": "Dots", "price": 400},
	{"id": "zigzag", "type": "pattern", "name": "Zigzag", "price": 450},
	{"id": "diamonds", "type": "pattern", "name": "Diamonds", "price": 500},
	# --- Tower models (1000 coins each) ------------------------------------
	{"id": "classic", "type": "tower", "name": "Classic Tower", "price": 0},
	{"id": "keep", "type": "tower", "name": "Stone Keep", "price": 1000},
	{"id": "wizard", "type": "tower", "name": "Wizard Spire", "price": 1000},
	{"id": "pagoda", "type": "tower", "name": "Pagoda", "price": 1000},
	{"id": "crystal", "type": "tower", "name": "Crystal Citadel", "price": 1000},
	{"id": "lighthouse", "type": "tower", "name": "Lighthouse", "price": 1000},
	# --- Troop skins for the moving soldiers (premium) ---------------------
	{"id": "footman", "type": "unit", "name": "Footman", "price": 0},
	{"id": "mace_guard", "type": "unit", "name": "Mace Guard", "price": 1600},
	{"id": "ranger", "type": "unit", "name": "Royal Ranger", "price": 1900},
	{"id": "knight", "type": "unit", "name": "Crown Knight", "price": 2400},
	{"id": "mage", "type": "unit", "name": "Battle Mage", "price": 2900},
]

## The item dictionary for `id`, or {} when unknown.
static func get_item(id: String) -> Dictionary:
	for item in ITEMS:
		if String(item["id"]) == id:
			return item
	return {}

static func has_item(id: String) -> bool:
	return not get_item(id).is_empty()

## All items of one type, in catalog order.
static func items_of_type(type: String) -> Array:
	var out: Array = []
	for item in ITEMS:
		if String(item["type"]) == type:
			out.append(item)
	return out

## "color" for solid and two-tone items, "pattern" for patterns, "" if unknown.
static func slot_of(id: String) -> String:
	var item := get_item(id)
	if item.is_empty():
		return ""
	var type: String = String(item["type"])
	if type == TYPE_PATTERN or type == TYPE_TOWER or type == TYPE_UNIT:
		return type
	return TYPE_COLOR

static func is_free(id: String) -> bool:
	return int(get_item(id).get("price", 0)) <= 0
