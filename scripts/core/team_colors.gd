extends RefCounted
## Single source of truth for team colors.
##
## Towers, city buildings, territory fills, soldiers and the HUD all read
## their team colors from here, so changing red/blue/gray for the whole game
## (every level) means editing only this file.
##
## The player's look can be changed in the shop (scripts/campaign/cosmetics.gd).
## The PLAYER* consts below are the defaults; the live player colors are the
## player_* static vars, set by CampaignManager via set_player_look().

const TowerData := preload("res://scripts/towers/tower_data.gd")

## Base team colors (tower body, flag, city tint, HUD accents).
const PLAYER := Color(0.85, 0.18, 0.18)
const ENEMY := Color(0.18, 0.42, 0.9)
## Second enemy faction (levels 7+): purple, distinct from red/blue/gray.
const ENEMY2 := Color(0.58, 0.26, 0.82)
const NEUTRAL := Color(0.56, 0.57, 0.6)

## Moving soldier units.
const PLAYER_SOLDIER := Color(0.9, 0.22, 0.2)
const ENEMY_SOLDIER := Color(0.2, 0.45, 0.95)
const ENEMY2_SOLDIER := Color(0.64, 0.3, 0.9)
const NEUTRAL_SOLDIER := Color(0.6, 0.6, 0.62)

## Translucent territory (city region) fills.
const PLAYER_TERRITORY := Color(0.95, 0.27, 0.22, 0.4)
const ENEMY_TERRITORY := Color(0.24, 0.5, 0.98, 0.4)
const ENEMY2_TERRITORY := Color(0.66, 0.34, 0.94, 0.4)
const NEUTRAL_TERRITORY := Color(0.62, 0.64, 0.68, 0.22)

const PATTERN_SIZE := 32

# --- Live player look (shop) --------------------------------------------
static var player_primary: Color = PLAYER
static var player_secondary: Color = PLAYER
static var player_two_tone: bool = false
static var player_pattern: String = "none"
## Equipped shop tower model ("classic" = the original tower.tscn model).
static var player_tower: String = "classic"
## Equipped shop troop skin (see scripts/soldiers/soldier_skins.gd).
static var player_unit: String = "footman"
static var player_soldier: Color = PLAYER_SOLDIER
static var player_territory: Color = PLAYER_TERRITORY
static var _pattern_cache: Dictionary = {}

## Applies the equipped shop look. The default red keeps the exact original
## soldier / territory tints so the default game looks unchanged.
static func set_player_look(primary: Color, secondary: Color, two_tone: bool, pattern: String) -> void:
	player_primary = primary
	player_secondary = secondary if two_tone else primary
	player_two_tone = two_tone
	player_pattern = pattern if pattern != "" else "none"
	if primary.is_equal_approx(PLAYER):
		player_soldier = PLAYER_SOLDIER
		player_territory = PLAYER_TERRITORY
	else:
		player_soldier = primary.lightened(0.06)
		player_territory = Color(primary.lightened(0.1), 0.4)

static func set_player_tower(id: String) -> void:
	player_tower = id if id != "" else "classic"

static func set_player_unit(id: String) -> void:
	player_unit = id if id != "" else "footman"

static func for_owner(owner_type: int) -> Color:
	match owner_type:
		TowerData.Owner.PLAYER:
			return player_primary
		TowerData.Owner.ENEMY:
			return ENEMY
		TowerData.Owner.ENEMY2:
			return ENEMY2
	return NEUTRAL

static func soldier_for_owner(owner_type: int) -> Color:
	match owner_type:
		TowerData.Owner.PLAYER:
			return player_soldier
		TowerData.Owner.ENEMY:
			return ENEMY_SOLDIER
		TowerData.Owner.ENEMY2:
			return ENEMY2_SOLDIER
	return NEUTRAL_SOLDIER

static func territory_for_owner(owner_type: int) -> Color:
	match owner_type:
		TowerData.Owner.PLAYER:
			return player_territory
		TowerData.Owner.ENEMY:
			return ENEMY_TERRITORY
		TowerData.Owner.ENEMY2:
			return ENEMY2_TERRITORY
	return NEUTRAL_TERRITORY

# --- Patterns (drawn in code, no image assets) --------------------------

## The second color a pattern is drawn with: the secondary color for a
## two-tone look, otherwise a darker (or lighter, for dark colors) shade.
static func pattern_second(primary: Color, secondary: Color, two_tone: bool) -> Color:
	if two_tone:
		return secondary
	return primary.darkened(0.35) if primary.get_luminance() > 0.25 else primary.lightened(0.35)

## True where pixel (x, y) of a PATTERN_SIZE tile uses the second color.
static func pattern_mask(pattern: String, x: int, y: int) -> bool:
	match pattern:
		"stripes":
			return posmod(floori((x + y) / 8.0), 2) == 1
		"checker":
			return posmod(floori(x / 8.0) + floori(y / 8.0), 2) == 1
		"dots":
			var dx: float = float(posmod(x, 16)) - 7.5
			var dy: float = float(posmod(y, 16)) - 7.5
			return dx * dx + dy * dy < 20.0
		"zigzag":
			var offset: int = absi(posmod(x, 16) - 8)
			return posmod(floori((y + offset) / 8.0), 2) == 1
		"diamonds":
			return absi(posmod(x, 16) - 8) + absi(posmod(y, 16) - 8) < 6
	return false

## Tileable pattern texture in colors a/b (cached). null for "none"/unknown.
static func pattern_texture(pattern: String, a: Color, b: Color) -> Texture2D:
	if pattern == "" or pattern == "none":
		return null
	var key: String = "%s|%s|%s" % [pattern, a.to_html(), b.to_html()]
	if _pattern_cache.has(key):
		return _pattern_cache[key]
	var img := Image.create_empty(PATTERN_SIZE, PATTERN_SIZE, false, Image.FORMAT_RGBA8)
	var any_second := false
	for y in PATTERN_SIZE:
		for x in PATTERN_SIZE:
			var second: bool = pattern_mask(pattern, x, y)
			any_second = any_second or second
			img.set_pixel(x, y, b if second else a)
	if not any_second:
		return null
	var tex := ImageTexture.create_from_image(img)
	_pattern_cache[key] = tex
	return tex

## Texture for the currently equipped player look, or null when plain.
static func player_pattern_texture() -> Texture2D:
	return pattern_texture(player_pattern, player_primary, pattern_second(player_primary, player_secondary, player_two_tone))
