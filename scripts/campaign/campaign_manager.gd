extends Node
## Autoload singleton: owns the campaign level list, unlock progression,
## per-difficulty completion, medals, rewards and the coin/gem wallet, and
## saves all of it immediately so progress survives app restarts. Menu and
## gameplay scenes only read/write progression through this singleton; they
## never touch the save file or the level list directly.
##
## Progress is keyed by the stable level id (the NN of level_NN.tres) and the
## difficulty key ("easy" / "normal" / "hard"), never by list or UI index:
##     levels["3"]["normal"] = {completed, medal, reward_claimed, wins}
## Every difficulty is completed, awarded and rewarded independently. Rewards
## are granted only by record_victory() and only while reward_claimed is
## false, so replays never pay twice. Defeat or quitting never calls it.

signal progression_changed
signal wallet_changed(coins: int, gems: int)
## Shop: a cosmetic (team color / pattern) was bought or equipped.
signal cosmetics_changed
## Royal Buildings: one was bought or upgraded (levels changed).
signal royal_buildings_changed

# Scripts are referenced via preload rather than their global class_name, so
# this autoload resolves them even on a first headless run before Godot has
# built its global script class cache.
const LevelData := preload("res://scripts/campaign/level_data.gd")
const ProgressStore := preload("res://scripts/campaign/progress_store.gd")
const RewardConfigScript := preload("res://scripts/campaign/reward_config.gd")
const DifficultyPresets := preload("res://scripts/core/difficulty.gd")
const Cosmetics := preload("res://scripts/campaign/cosmetics.gd")
const TeamColors := preload("res://scripts/core/team_colors.gd")
const RoyalBuildings := preload("res://scripts/campaign/royal_buildings.gd")
const IronwallAbilities := preload("res://scripts/campaign/ironwall_abilities.gd")

const SAVE_PATH := "user://campaign_progress.json"
const REWARD_CONFIG_PATH := "res://resources/configs/campaign_rewards.tres"
## Every level runs this one scene; only its layout file differs.
const LEVEL_SCENE_PATH := "res://scenes/levels/level.tscn"
const LEVEL_LAYOUT_PATTERN := "res://resources/levels/level_%02d.tres"
## Crown Hunt challenge layouts are discovered separately from the campaign.
const CROWN_LAYOUT_PATTERN := "res://resources/levels/crown_%02d.tres"
const CROWN_EXTRA_KEY := "crown_hunt"
## Ironwall Siege layouts/lives in their own section and save namespace.
const IRONWALL_LAYOUT_PATTERN := "res://resources/levels/ironwall_%02d.tres"
const IRONWALL_EXTRA_KEY := "ironwall_siege"
## The three-way circle/triangle Ironwall stages start at this stage id.
## Ability purchases for stages 1..5 keep their original save keys so old
## rectangular-stage upgrades still load; new stages use versioned keys.
const IRONWALL_THREE_WAY_FIRST_ID := 6
const IRONWALL_LAYOUT_VERSION := 2
## Placeholder entries ("coming soon") fill the list up to this count.
const MIN_LISTED_LEVELS := 5

var _level_list: Array[LevelData] = []
var _crown_level_list: Array[LevelData] = []
var _ironwall_level_list: Array[LevelData] = []
## Crown Hunt run state (separate from normal campaign progression).
var _crown_mode: bool = false
var _current_crown_id: int = -1
var _open_crown_panel_once: bool = false
## Ironwall Siege run state (third standalone section).
var _ironwall_mode: bool = false
var _current_ironwall_id: int = -1
var _open_ironwall_panel_once: bool = false
## Which map the shared campaign/crown select screen should show.
var _menu_crown_map: bool = false
var _menu_ironwall_map: bool = false
var _unlocked_ids: Array[int] = [1] # Level 1 is always unlocked.
var _tutorial_step: int = 0
var _tutorial_skipped: bool = false
## Difficulty last chosen on the campaign map. start_level() sets it, so it is
## also the difficulty of the run in progress (Retry keeps it).
var _difficulty: int = 1
var _current_level_id: int = 1
var _coins: int = 0
var _gems: int = 0
## level id (String) -> {difficulty key -> {completed, medal, reward_claimed, wins}}
var _level_progress: Dictionary = {}
var _reward_config: RewardConfigScript
var _store: ProgressStore
## Filled by record_victory(); the campaign map plays it once on return.
var _pending_celebration: Dictionary = {}
## Level the campaign map should scroll to next time it opens (-1 = current).
var _focus_level_id: int = -1
## TEMPORARY developer testing toggle (campaign map "Dev" button, debug runs
## only). Off by default and never saved: while on, every level/difficulty is
## open; saved victories, medals, rewards and the saved unlock list are untouched.
var _dev_unlock_all: bool = false
## Shop: bought (non-free) cosmetic ids and the equipped color / pattern.
## Saved under the optional "cosmetics" key: {owned, color, pattern, tower, unit}.
var _owned_cosmetics: Array[String] = []
var _equipped_color: String = Cosmetics.DEFAULT_COLOR
var _equipped_pattern: String = Cosmetics.DEFAULT_PATTERN
var _equipped_tower: String = Cosmetics.DEFAULT_TOWER
var _equipped_unit: String = Cosmetics.DEFAULT_UNIT
## Extra data sections owned by other systems (currently the settlement). They
## live in this same save file so the whole game has one progress file and one
## crash-safe writer; CampaignManager only stores and returns them verbatim.
var _extra_save: Dictionary = {}
## Royal Buildings catalog id -> owned level (1..10); missing = not owned.
var _royal_buildings: Dictionary = {}

func _ready() -> void:
	_reward_config = _load_reward_config()
	_level_list = _build_default_level_list()
	_crown_level_list = _build_crown_level_list()
	_ironwall_level_list = _build_ironwall_level_list()
	_store = ProgressStore.new(SAVE_PATH)
	_load_progress()
	_apply_cosmetics()

# --- Level list ------------------------------------------------------------

func get_level_list() -> Array[LevelData]:
	return _level_list

func get_level(id: int) -> LevelData:
	for level in _level_list:
		if level.id == id:
			return level
	return null

## Position of the level in the campaign (0-based), or -1.
func get_level_index(id: int) -> int:
	for i in _level_list.size():
		if _level_list[i].id == id:
			return i
	return -1

func get_playable_level_count() -> int:
	var count := 0
	for level in _level_list:
		if level.is_playable():
			count += 1
	return count

## Level list built from the layout files on disk: every
## res://resources/levels/level_XX.tres (01, 02, 03 ... with no gaps) becomes
## a playable level that runs the shared level scene. Adding a level means
## adding one .tres file; no code or menu change. Ids after the last layout
## are listed as "coming soon" placeholders up to MIN_LISTED_LEVELS.
func _build_default_level_list() -> Array[LevelData]:
	var list: Array[LevelData] = []
	var id := 1
	while ResourceLoader.exists(layout_path_for(id)):
		var level := _make_level(id, "Level %d" % id, LEVEL_SCENE_PATH, layout_path_for(id))
		_read_layout_info(level)
		list.append(level)
		id += 1
	while id <= MIN_LISTED_LEVELS:
		list.append(_make_level(id, "Level %d" % id, "", ""))
		id += 1
	return list

func layout_path_for(id: int) -> String:
	return LEVEL_LAYOUT_PATTERN % id

## Crown Hunt levels are discovered from crown_NN.tres files and kept in a
## separate list so normal campaign progress, unlocks and rewards are untouched.
func _build_crown_level_list() -> Array[LevelData]:
	var list: Array[LevelData] = []
	var id := 1
	while ResourceLoader.exists(CROWN_LAYOUT_PATTERN % id):
		var level := _make_level(id, "Crown %d" % id, LEVEL_SCENE_PATH, CROWN_LAYOUT_PATTERN % id)
		_read_layout_info(level)
		list.append(level)
		id += 1
	return list

func get_crown_level_list() -> Array[LevelData]:
	return _crown_level_list

func get_crown_level(id: int) -> LevelData:
	for level in _crown_level_list:
		if level.id == id:
			return level
	return null

func get_crown_level_count() -> int:
	return _crown_level_list.size()

## Ironwall Siege levels are discovered from ironwall_NN.tres files. The
## section has its own list, save section, completion marks and rewards.
func _build_ironwall_level_list() -> Array[LevelData]:
	var list: Array[LevelData] = []
	var id := 1
	while ResourceLoader.exists(IRONWALL_LAYOUT_PATTERN % id):
		var level := _make_level(id, "Ironwall %d" % id, LEVEL_SCENE_PATH, IRONWALL_LAYOUT_PATTERN % id)
		_read_layout_info(level)
		list.append(level)
		id += 1
	return list

func get_ironwall_level_list() -> Array[LevelData]:
	return _ironwall_level_list

func get_ironwall_level(id: int) -> LevelData:
	for level in _ironwall_level_list:
		if level.id == id:
			return level
	return null

func get_ironwall_level_count() -> int:
	return _ironwall_level_list.size()

func get_ironwall_level_index(id: int) -> int:
	for i in _ironwall_level_list.size():
		if _ironwall_level_list[i].id == id:
			return i
	return -1

func _make_level(id: int, display_name: String, scene_path: String, layout_path: String) -> LevelData:
	var level := LevelData.new()
	level.id = id
	level.display_name = display_name
	level.scene_path = scene_path
	level.layout_path = layout_path
	return level

## Copies the optional name, description and reward overrides from the
## level's layout file, so they are edited next to the level's towers.
func _read_layout_info(level: LevelData) -> void:
	var layout: Resource = load(level.layout_path)
	if layout == null:
		return
	var title_value: Variant = layout.get("display_name")
	if typeof(title_value) == TYPE_STRING:
		level.title = title_value
	var description_value: Variant = layout.get("description")
	if typeof(description_value) == TYPE_STRING:
		level.description = description_value
	var coins_value: Variant = layout.get("reward_coins")
	if typeof(coins_value) == TYPE_PACKED_INT32_ARRAY:
		level.reward_coins = coins_value
	var gems_value: Variant = layout.get("reward_gems")
	if typeof(gems_value) == TYPE_PACKED_INT32_ARRAY:
		level.reward_gems = gems_value
	if layout.has_method("is_crown_hunt") and bool(layout.call("is_crown_hunt")):
		level.is_crown_hunt = true
	var hold_value: Variant = layout.get("crown_hold_seconds")
	if _is_number(hold_value):
		level.crown_hold_seconds = float(hold_value)
	if layout.has_method("is_ironwall_siege") and bool(layout.call("is_ironwall_siege")):
		level.is_ironwall_siege = true
	var citadel_hold_value: Variant = layout.get("citadel_hold_seconds")
	if _is_number(citadel_hold_value):
		level.citadel_hold_seconds = float(citadel_hold_value)

# --- Unlocks ---------------------------------------------------------------

## Per-difficulty unlock rule (every level): the first level is open on every
## difficulty; any other level is open on difficulty d only once the previous
## level was won on that same difficulty (Easy 1 -> Easy 2, Normal 1 ->
## Normal 2, Hard 1 -> Hard 2). Derived from saved victories only.
func is_difficulty_unlocked(level_id: int, difficulty: int) -> bool:
	if is_dev_unlock_all():
		return get_level_index(level_id) >= 0
	return _is_unlocked_by_progress(level_id, difficulty)

## True while the temporary developer unlock is active (debug runs only).
func is_dev_unlock_all() -> bool:
	return _dev_unlock_all and OS.is_debug_build()

## Developer testing toggle (session only, not saved). Ignored in release.
func set_dev_unlock_all(on: bool) -> void:
	if not OS.is_debug_build() or on == _dev_unlock_all:
		return
	_dev_unlock_all = on
	print("CampaignManager: dev unlock-all ", "ON" if on else "OFF")
	progression_changed.emit()

## The real rule from saved victories, ignoring the developer switch.
func _is_level_open_by_progress(id: int) -> bool:
	for d in DifficultyPresets.COUNT:
		if _is_unlocked_by_progress(id, d):
			return true
	return false

func _is_unlocked_by_progress(level_id: int, difficulty: int) -> bool:
	var index: int = get_level_index(level_id)
	if index < 0:
		return false
	if index == 0:
		return true
	var d: int = DifficultyPresets.clamp_level(difficulty)
	return is_difficulty_completed(_level_list[index - 1].id, d)

## True when the level is open on at least one difficulty.
func is_level_unlocked(id: int) -> bool:
	for d in DifficultyPresets.COUNT:
		if is_difficulty_unlocked(id, d):
			return true
	return false

## `preferred` if that difficulty is open for the level, otherwise the first
## open difficulty (Easy first); -1 when the level is fully locked.
func get_unlocked_difficulty(level_id: int, preferred: int) -> int:
	var p: int = DifficultyPresets.clamp_level(preferred)
	if is_difficulty_unlocked(level_id, p):
		return p
	for d in DifficultyPresets.COUNT:
		if is_difficulty_unlocked(level_id, d):
			return d
	return -1

## Rebuilds the saved legacy "unlocked" list (level open on any difficulty)
## from the per-difficulty rule so the save file stays consistent.
func _refresh_unlocked_ids() -> void:
	var ids: Array[int] = []
	for level in _level_list:
		if _is_level_open_by_progress(level.id):
			ids.append(level.id)
	if ids.is_empty():
		ids.append(1)
	_unlocked_ids = ids

func unlock_level(id: int) -> void:
	if get_level(id) == null:
		push_warning("CampaignManager: tried to unlock unknown level id %d" % id)
		return
	if not _unlocked_ids.has(id):
		_unlocked_ids.append(id)
		_save_progress()
		progression_changed.emit()

## Legacy entry point: unlocks the next level in list order. Victories now go
## through record_victory(), which also does this.
func complete_level(id: int) -> void:
	var next_id := _get_next_level_id(id)
	if next_id != -1:
		unlock_level(next_id)

func _get_next_level_id(current_id: int) -> int:
	for i in _level_list.size():
		if _level_list[i].id == current_id:
			if i + 1 < _level_list.size():
				return _level_list[i + 1].id
			return -1
	return -1

## Next level id in list order, or -1 after the last level.
func get_next_level_id(current_id: int) -> int:
	return _get_next_level_id(current_id)

## Highest unlocked level id in campaign order.
func get_highest_unlocked_level_id() -> int:
	var best := 1
	for level in _level_list:
		# Real progress only, so dev unlock never leaks into the save file.
		if _is_level_open_by_progress(level.id):
			best = level.id
	return best

## The level the campaign map highlights: the furthest unlocked playable level.
func get_current_campaign_level_id() -> int:
	var current := 1
	for level in _level_list:
		# Real progress only: in dev mode the map still marks the true current level.
		if level.is_playable() and _is_level_open_by_progress(level.id):
			current = level.id
	return current

## Level the campaign map should scroll to when it opens.
func get_focus_level_id() -> int:
	if _focus_level_id != -1 and get_level(_focus_level_id) != null:
		return _focus_level_id
	return get_current_campaign_level_id()

func set_focus_level_id(id: int) -> void:
	_focus_level_id = id

# --- Starting a level ------------------------------------------------------

## Opens a level through the shared level scene with the chosen difficulty
## and remembers which level is being played, so the level controller (and
## Retry) load the right layout and difficulty.
func start_level(id: int, difficulty: int = -1, preloaded_scene: PackedScene = null) -> bool:
	var level := get_level(id)
	if level == null or not level.is_playable():
		return false
	# A locked difficulty can never be started (per-difficulty unlock rule).
	var d: int = _difficulty if difficulty < 0 else DifficultyPresets.clamp_level(difficulty)
	if not is_difficulty_unlocked(id, d):
		return false
	if difficulty >= 0:
		set_difficulty(d)
	_current_level_id = id
	_focus_level_id = id
	_crown_mode = false
	_current_crown_id = -1
	_open_crown_panel_once = false
	_ironwall_mode = false
	_current_ironwall_id = -1
	_open_ironwall_panel_once = false
	_menu_crown_map = false
	_menu_ironwall_map = false
	if preloaded_scene != null:
		get_tree().change_scene_to_packed(preloaded_scene)
	else:
		get_tree().change_scene_to_file(level.scene_path)
	return true

## Opens a Crown Hunt challenge through the same level scene. Crown Hunt has
## its own level list and completion tracking, so normal campaign saves,
## unlocks, medals and rewards are never affected.
func start_crown_level(id: int, difficulty: int = -1, preloaded_scene: PackedScene = null) -> bool:
	var level := get_crown_level(id)
	if level == null or not level.is_playable():
		return false
	var d: int = _difficulty if difficulty < 0 else DifficultyPresets.clamp_level(difficulty)
	if difficulty >= 0:
		set_difficulty(d)
	_crown_mode = true
	_current_crown_id = id
	_open_crown_panel_once = false
	_ironwall_mode = false
	_current_ironwall_id = -1
	_open_ironwall_panel_once = false
	_menu_crown_map = true
	_menu_ironwall_map = false
	if preloaded_scene != null:
		get_tree().change_scene_to_packed(preloaded_scene)
	else:
		get_tree().change_scene_to_file(level.scene_path)
	return true

## Opens an Ironwall Siege stage. Pass resume=false to discard any saved
## mid-battle snapshot and start the stage from the beginning.
func start_ironwall_level(id: int, difficulty: int = -1, preloaded_scene: PackedScene = null, resume: bool = true) -> bool:
	var level := get_ironwall_level(id)
	if level == null or not level.is_playable():
		return false
	var d: int = _difficulty if difficulty < 0 else DifficultyPresets.clamp_level(difficulty)
	if difficulty >= 0:
		set_difficulty(d)
	if not resume:
		clear_ironwall_in_progress(id, d, true)
	_ironwall_mode = true
	_current_ironwall_id = id
	_open_ironwall_panel_once = false
	_open_crown_panel_once = false
	_crown_mode = false
	_current_crown_id = -1
	_menu_crown_map = false
	_menu_ironwall_map = true
	if preloaded_scene != null:
		get_tree().change_scene_to_packed(preloaded_scene)
	else:
		get_tree().change_scene_to_file(level.scene_path)
	return true

func is_crown_mode() -> bool:
	return _crown_mode

func get_current_crown_id() -> int:
	return _current_crown_id

func is_ironwall_mode() -> bool:
	return _ironwall_mode

func get_current_ironwall_id() -> int:
	return _current_ironwall_id

## Ask the campaign map to open on the Crown Hunt map after returning.
func request_open_crown_panel() -> void:
	_open_crown_panel_once = true
	_menu_crown_map = true
	_menu_ironwall_map = false

func consume_open_crown_panel() -> bool:
	var requested := _open_crown_panel_once
	_open_crown_panel_once = false
	return requested

func is_menu_crown_map() -> bool:
	return _menu_crown_map

func set_menu_crown_map(on: bool) -> void:
	_menu_crown_map = on
	if on:
		_menu_ironwall_map = false

func request_open_ironwall_panel() -> void:
	_open_ironwall_panel_once = true
	_menu_ironwall_map = true
	_menu_crown_map = false

func consume_open_ironwall_panel() -> bool:
	var requested := _open_ironwall_panel_once
	_open_ironwall_panel_once = false
	return requested

func is_menu_ironwall_map() -> bool:
	return _menu_ironwall_map

func set_menu_ironwall_map(on: bool) -> void:
	_menu_ironwall_map = on
	if on:
		_menu_crown_map = false

func get_current_level_id() -> int:
	return _current_level_id

func get_difficulty() -> int:
	return _difficulty

func set_difficulty(value: int) -> void:
	var clamped := DifficultyPresets.clamp_level(value)
	if clamped == _difficulty:
		return
	_difficulty = clamped
	_save_progress()

# --- Per-difficulty progress, medals and rewards ---------------------------

## Copy of {completed, medal, reward_claimed, wins} for one level/difficulty.
func get_difficulty_progress(level_id: int, difficulty: int) -> Dictionary:
	var entry := _peek(level_id, difficulty)
	if entry.is_empty():
		return _blank_entry()
	return entry.duplicate()

func is_difficulty_completed(level_id: int, difficulty: int) -> bool:
	return _as_bool(_peek(level_id, difficulty).get("completed", false))

func has_medal(level_id: int, difficulty: int) -> bool:
	return _as_bool(_peek(level_id, difficulty).get("medal", false))

func is_reward_claimed(level_id: int, difficulty: int) -> bool:
	return _as_bool(_peek(level_id, difficulty).get("reward_claimed", false))

## True once the level was won on any difficulty.
func is_level_completed(level_id: int) -> bool:
	for d in DifficultyPresets.COUNT:
		if is_difficulty_completed(level_id, d):
			return true
	return false

func get_level_medal_count(level_id: int) -> int:
	var count := 0
	for d in DifficultyPresets.COUNT:
		if has_medal(level_id, d):
			count += 1
	return count

func get_total_medal_count() -> int:
	var count := 0
	for level in _level_list:
		if level.is_playable():
			count += get_level_medal_count(level.id)
	return count

func get_max_medal_count() -> int:
	return get_playable_level_count() * DifficultyPresets.COUNT

func get_completed_level_count() -> int:
	var count := 0
	for level in _level_list:
		if level.is_playable() and is_level_completed(level.id):
			count += 1
	return count

func get_coins() -> int:
	return _coins

func get_gems() -> int:
	return _gems

## Adds coins from a non-level source (currently the settlement's offline
## income) and saves immediately so the reward can never be granted twice.
func add_coins(amount: int) -> void:
	if amount <= 0:
		return
	_coins += amount
	_save_progress()
	wallet_changed.emit(_coins, _gems)

## Spends coins if the wallet can cover the price. Returns false (and changes
## nothing) when it cannot, so callers can never push the balance negative.
func spend_coins(amount: int) -> bool:
	if amount < 0 or _coins < amount:
		return false
	if amount > 0:
		_coins -= amount
		_save_progress()
		wallet_changed.emit(_coins, _gems)
	return true

## Persists every extra section added with set_extra_save(), atomically with
## the campaign data. Used by systems that change state without a coin move.
func save_progress() -> void:
	_save_progress()

## Stores a system-owned section (e.g. "settlement") in the save file. The
## data is written on the next campaign save; pass through spend_coins() /
## add_coins() / save_progress() to commit it.
func set_extra_save(key: String, data: Dictionary) -> void:
	_extra_save[key] = data.duplicate(true)

## Copy of a system section, or {} when that system never saved.
func get_extra_save(key: String) -> Dictionary:
	var value: Variant = _extra_save.get(key, null)
	if typeof(value) != TYPE_DICTIONARY:
		return {}
	return (value as Dictionary).duplicate(true)

## Reward for winning a level on a difficulty: {"coins": int, "gems": int}.
## Central table (RewardConfig) unless the level's layout overrides it.
func get_reward(level_id: int, difficulty: int) -> Dictionary:
	var d := DifficultyPresets.clamp_level(difficulty)
	var coins := 0
	var gems := 0
	if _reward_config != null:
		coins = _reward_config.coins_for(maxi(get_level_index(level_id), 0), d)
		gems = _reward_config.gems_for(d)
	var level := get_level(level_id)
	if level != null:
		if d < level.reward_coins.size() and level.reward_coins[d] > 0:
			coins = level.reward_coins[d]
		if d < level.reward_gems.size() and level.reward_gems[d] > 0:
			gems = level.reward_gems[d]
	return {"coins": coins, "gems": gems}

## Coins granted by the map rewarded-video button (Campaign and Crown Hunt
## maps share this one value/placement): 200 minimum plus 20 for every Easy
## clear, 30 for every Normal clear and 40 for every Hard clear.
func get_map_ad_reward_coins() -> int:
	if _reward_config == null:
		return 0
	var easy_clears: int = get_completed_level_count_for_difficulty(DifficultyPresets.Level.EASY)
	var normal_clears: int = get_completed_level_count_for_difficulty(DifficultyPresets.Level.NORMAL)
	var hard_clears: int = get_completed_level_count_for_difficulty(DifficultyPresets.Level.HARD)
	return _reward_config.map_ad_coins_for(easy_clears, normal_clears, hard_clears)

## Number of campaign levels won on one difficulty (per-difficulty progress).
func get_completed_level_count_for_difficulty(difficulty: int) -> int:
	var d: int = DifficultyPresets.clamp_level(difficulty)
	var count := 0
	for level in _level_list:
		if level.is_playable() and is_difficulty_completed(level.id, d):
			count += 1
	return count

## The only place victories are recorded. Marks ONLY this level/difficulty as
## completed, awards its medal, grants its reward once, unlocks the next level
## and saves immediately. Returns what happened for the victory screen:
## {level_id, difficulty, first_clear, medal_new, coins, gems,
##  reward_already_claimed, unlocked_level_id, total_coins, total_gems}
func record_victory(level_id: int, difficulty: int) -> Dictionary:
	var d := DifficultyPresets.clamp_level(difficulty)
	var result := {
		"level_id": level_id,
		"difficulty": d,
		"first_clear": false,
		"medal_new": false,
		"coins": 0,
		"gems": 0,
		"reward_already_claimed": false,
		"unlocked_level_id": -1,
		"unlocked_difficulty": -1,
		"level_newly_opened": false,
		"total_coins": _coins,
		"total_gems": _gems,
	}
	var level := get_level(level_id)
	if level == null:
		push_warning("CampaignManager: victory on unknown level id %d" % level_id)
		return result
	# Unlock state of the next level BEFORE this win is stored.
	var next_id := _get_next_level_id(level_id)
	# Uses the real rule so wins still unlock/celebrate correctly in dev mode.
	var next_was_unlocked: bool = next_id == -1 or _is_unlocked_by_progress(next_id, d)
	var next_level_was_open: bool = next_id == -1 or _is_level_open_by_progress(next_id)
	var entry := _entry(level_id, d)
	result["first_clear"] = not _as_bool(entry["completed"])
	entry["completed"] = true
	entry["wins"] = _as_int(entry["wins"], 0) + 1
	if not _as_bool(entry["medal"]):
		entry["medal"] = true
		result["medal_new"] = true
	if _as_bool(entry["reward_claimed"]):
		result["reward_already_claimed"] = true
	else:
		var reward := get_reward(level_id, d)
		var coins: int = reward["coins"]
		var gems: int = reward["gems"]
		_coins += coins
		_gems += gems
		entry["reward_claimed"] = true
		result["coins"] = coins
		result["gems"] = gems
	# Winning on difficulty d opens only the next level's same difficulty.
	if not next_was_unlocked:
		result["unlocked_level_id"] = next_id
		result["unlocked_difficulty"] = d
		result["level_newly_opened"] = not next_level_was_open
	_refresh_unlocked_ids()
	result["total_coins"] = _coins
	result["total_gems"] = _gems
	_focus_level_id = next_id if int(result["unlocked_level_id"]) != -1 else level_id
	if bool(result["medal_new"]) or int(result["unlocked_level_id"]) != -1:
		_pending_celebration = {
			"level_id": level_id,
			"difficulty": d if bool(result["medal_new"]) else -1,
			"unlocked_level_id": result["unlocked_level_id"],
			"unlocked_difficulty": result["unlocked_difficulty"],
			"level_newly_opened": result["level_newly_opened"],
		}
	_save_progress()
	progression_changed.emit()
	wallet_changed.emit(_coins, _gems)
	return result

## Newly earned medal / unlock to animate on the campaign map, once.
func consume_celebration() -> Dictionary:
	var celebration := _pending_celebration
	_pending_celebration = {}
	return celebration

# --- Crown Hunt progress ---------------------------------------------------

## True when the Crown Hunt level was cleared on `difficulty`. Stored in the
## existing save file under extra.crown_hunt; no coins/gems/medals are used.
func is_crown_level_completed(level_id: int, difficulty: int) -> bool:
	var section := get_extra_save(CROWN_EXTRA_KEY)
	var completed_value: Variant = section.get("completed", {})
	if typeof(completed_value) != TYPE_DICTIONARY:
		return false
	var completed: Dictionary = completed_value
	var level_value: Variant = completed.get(str(level_id), {})
	if typeof(level_value) != TYPE_DICTIONARY:
		return false
	var level_entry: Dictionary = level_value
	var key := DifficultyPresets.key_for(DifficultyPresets.clamp_level(difficulty))
	return _as_bool(level_entry.get(key, false))

## True when the Crown Hunt level was cleared on any difficulty.
func is_crown_level_cleared_any(level_id: int) -> bool:
	for d in DifficultyPresets.COUNT:
		if is_crown_level_completed(level_id, d):
			return true
	return false

## Total Crown Hunt clears across all levels and difficulties (for the map HUD).
func get_crown_cleared_count() -> int:
	var count := 0
	for level in _crown_level_list:
		for d in DifficultyPresets.COUNT:
			if is_crown_level_completed(level.id, d):
				count += 1
	return count

func get_crown_max_clears() -> int:
	return _crown_level_list.size() * DifficultyPresets.COUNT

## Marks a Crown Hunt clear and saves immediately. Returns {level_id,
## difficulty, first_clear}. Does not touch normal campaign progression.
func record_crown_victory(level_id: int, difficulty: int) -> Dictionary:
	var d := DifficultyPresets.clamp_level(difficulty)
	var dkey := DifficultyPresets.key_for(d)
	var section := get_extra_save(CROWN_EXTRA_KEY)
	var completed: Dictionary = {}
	var completed_value: Variant = section.get("completed", {})
	if typeof(completed_value) == TYPE_DICTIONARY:
		completed = (completed_value as Dictionary).duplicate(true)
	var level_value: Variant = completed.get(str(level_id), {})
	var level_entry: Dictionary = {}
	if typeof(level_value) == TYPE_DICTIONARY:
		level_entry = (level_value as Dictionary).duplicate()
	var first_clear: bool = not _as_bool(level_entry.get(dkey, false))
	level_entry[dkey] = true
	completed[str(level_id)] = level_entry
	section["completed"] = completed
	set_extra_save(CROWN_EXTRA_KEY, section)
	save_progress()
	progression_changed.emit()
	return {"level_id": level_id, "difficulty": d, "first_clear": first_clear}

# --- Ironwall Siege progress ----------------------------------------------

## Royal Mint in Ironwall Siege: +5% stage-clear coins per building level.
func get_ironwall_mint_multiplier() -> float:
	return 1.0 + float(RoyalBuildings.PERCENT_PER_LEVEL * get_royal_building_level(RoyalBuildings.ID_MINT)) / 100.0

## First-clear coin/gem reward for an Ironwall stage on one difficulty. The
## Royal Mint's Ironwall bonus is folded into the coin amount so the stage
## panel and the result screen always show the exact payout.
func get_ironwall_reward(level_id: int, difficulty: int) -> Dictionary:
	var d := DifficultyPresets.clamp_level(difficulty)
	var coins := 0
	var gems := 0
	if _reward_config != null:
		var index: int = maxi(get_ironwall_level_index(level_id), 0)
		coins = _reward_config.ironwall_coins_for(index, d)
		gems = _reward_config.ironwall_gems_for(d)
	var level := get_ironwall_level(level_id)
	if level != null:
		if d < level.reward_coins.size() and level.reward_coins[d] > 0:
			coins = level.reward_coins[d]
		if d < level.reward_gems.size() and level.reward_gems[d] > 0:
			gems = level.reward_gems[d]
	coins = int(round(float(coins) * get_ironwall_mint_multiplier()))
	return {"coins": coins, "gems": gems}

func is_ironwall_level_completed(level_id: int, difficulty: int) -> bool:
	var section := get_extra_save(IRONWALL_EXTRA_KEY)
	var completed_value: Variant = section.get("completed", {})
	if typeof(completed_value) != TYPE_DICTIONARY:
		return false
	var level_value: Variant = (completed_value as Dictionary).get(str(level_id), {})
	if typeof(level_value) != TYPE_DICTIONARY:
		return false
	var key := DifficultyPresets.key_for(DifficultyPresets.clamp_level(difficulty))
	return _as_bool((level_value as Dictionary).get(key, false))

func is_ironwall_reward_claimed(level_id: int, difficulty: int) -> bool:
	var section := get_extra_save(IRONWALL_EXTRA_KEY)
	var claimed_value: Variant = section.get("claimed", {})
	if typeof(claimed_value) != TYPE_DICTIONARY:
		return false
	var level_value: Variant = (claimed_value as Dictionary).get(str(level_id), {})
	if typeof(level_value) != TYPE_DICTIONARY:
		return false
	var key := DifficultyPresets.key_for(DifficultyPresets.clamp_level(difficulty))
	return _as_bool((level_value as Dictionary).get(key, false))

func is_ironwall_level_cleared_any(level_id: int) -> bool:
	for d in DifficultyPresets.COUNT:
		if is_ironwall_level_completed(level_id, d):
			return true
	return false

func get_ironwall_cleared_count() -> int:
	var count := 0
	for level in _ironwall_level_list:
		for d in DifficultyPresets.COUNT:
			if is_ironwall_level_completed(level.id, d):
				count += 1
	return count

func get_ironwall_max_clears() -> int:
	return _ironwall_level_list.size() * DifficultyPresets.COUNT

func _ironwall_snapshot_key(level_id: int, difficulty: int) -> String:
	return "%d:%s" % [level_id, DifficultyPresets.key_for(DifficultyPresets.clamp_level(difficulty))]

## Saved mid-battle snapshot for one Ironwall stage/difficulty, or {}.
func get_ironwall_in_progress(level_id: int, difficulty: int) -> Dictionary:
	var section := get_extra_save(IRONWALL_EXTRA_KEY)
	var in_progress_value: Variant = section.get("in_progress", {})
	if typeof(in_progress_value) != TYPE_DICTIONARY:
		return {}
	var key := _ironwall_snapshot_key(level_id, difficulty)
	var snap_value: Variant = (in_progress_value as Dictionary).get(key, null)
	if typeof(snap_value) != TYPE_DICTIONARY:
		return {}
	return (snap_value as Dictionary).duplicate(true)

func has_ironwall_in_progress(level_id: int, difficulty: int) -> bool:
	return not get_ironwall_in_progress(level_id, difficulty).is_empty()

func has_any_ironwall_in_progress(level_id: int) -> bool:
	for d in DifficultyPresets.COUNT:
		if has_ironwall_in_progress(level_id, d):
			return true
	return false

## Stores a paused mid-battle snapshot. Saved immediately by default so a
## killed/backgrounded app can resume from the same moment.
func set_ironwall_in_progress(level_id: int, difficulty: int, snapshot: Dictionary, save_now: bool = true) -> void:
	var section := get_extra_save(IRONWALL_EXTRA_KEY)
	var in_progress: Dictionary = {}
	var previous: Variant = section.get("in_progress", {})
	if typeof(previous) == TYPE_DICTIONARY:
		in_progress = (previous as Dictionary).duplicate(true)
	in_progress[_ironwall_snapshot_key(level_id, difficulty)] = snapshot.duplicate(true)
	section["in_progress"] = in_progress
	set_extra_save(IRONWALL_EXTRA_KEY, section)
	if save_now:
		_save_progress()

func clear_ironwall_in_progress(level_id: int, difficulty: int, save_now: bool = true) -> void:
	var section := get_extra_save(IRONWALL_EXTRA_KEY)
	var previous: Variant = section.get("in_progress", {})
	if typeof(previous) != TYPE_DICTIONARY:
		return
	var in_progress: Dictionary = (previous as Dictionary).duplicate(true)
	var key := _ironwall_snapshot_key(level_id, difficulty)
	if not in_progress.has(key):
		return
	in_progress.erase(key)
	section["in_progress"] = in_progress
	set_extra_save(IRONWALL_EXTRA_KEY, section)
	if save_now:
		_save_progress()

## Marks an Ironwall clear, pays its first-clear reward once, removes any
## resume snapshot and saves immediately. Mirrors record_victory()'s result
## shape so the shared result screen can display it.
func record_ironwall_victory(level_id: int, difficulty: int) -> Dictionary:
	var d := DifficultyPresets.clamp_level(difficulty)
	var dkey := DifficultyPresets.key_for(d)
	var result := {
		"level_id": level_id,
		"difficulty": d,
		"first_clear": false,
		"medal_new": false,
		"coins": 0,
		"gems": 0,
		"reward_already_claimed": false,
		"unlocked_level_id": -1,
		"unlocked_difficulty": -1,
		"level_newly_opened": false,
		"total_coins": _coins,
		"total_gems": _gems,
	}
	if get_ironwall_level(level_id) == null:
		push_warning("CampaignManager: Ironwall victory on unknown level id %d" % level_id)
		return result
	var section := get_extra_save(IRONWALL_EXTRA_KEY)
	var completed: Dictionary = {}
	var completed_value: Variant = section.get("completed", {})
	if typeof(completed_value) == TYPE_DICTIONARY:
		completed = (completed_value as Dictionary).duplicate(true)
	var claimed: Dictionary = {}
	var claimed_value: Variant = section.get("claimed", {})
	if typeof(claimed_value) == TYPE_DICTIONARY:
		claimed = (claimed_value as Dictionary).duplicate(true)
	var level_done: Dictionary = {}
	var done_value: Variant = completed.get(str(level_id), {})
	if typeof(done_value) == TYPE_DICTIONARY:
		level_done = (done_value as Dictionary).duplicate()
	result["first_clear"] = not _as_bool(level_done.get(dkey, false))
	level_done[dkey] = true
	completed[str(level_id)] = level_done
	var level_claimed: Dictionary = {}
	var claim_value: Variant = claimed.get(str(level_id), {})
	if typeof(claim_value) == TYPE_DICTIONARY:
		level_claimed = (claim_value as Dictionary).duplicate()
	if _as_bool(level_claimed.get(dkey, false)):
		result["reward_already_claimed"] = true
	else:
		var reward := get_ironwall_reward(level_id, d)
		var coins: int = int(reward["coins"])
		var gems: int = int(reward["gems"])
		_coins += coins
		_gems += gems
		level_claimed[dkey] = true
		result["coins"] = coins
		result["gems"] = gems
	claimed[str(level_id)] = level_claimed
	section["completed"] = completed
	section["claimed"] = claimed
	var in_progress: Dictionary = {}
	var in_progress_value: Variant = section.get("in_progress", {})
	if typeof(in_progress_value) == TYPE_DICTIONARY:
		in_progress = (in_progress_value as Dictionary).duplicate(true)
	in_progress.erase(_ironwall_snapshot_key(level_id, d))
	section["in_progress"] = in_progress
	set_extra_save(IRONWALL_EXTRA_KEY, section)
	result["total_coins"] = _coins
	result["total_gems"] = _gems
	_save_progress()
	progression_changed.emit()
	wallet_changed.emit(_coins, _gems)
	return result

# --- Ironwall Siege: per-tower abilities (bought/upgraded with coins) -----

func _ironwall_ability_key(level_id: int, tower_id: int) -> String:
	if level_id >= IRONWALL_THREE_WAY_FIRST_ID:
		return "v%d:%d:%d" % [IRONWALL_LAYOUT_VERSION, level_id, tower_id]
	return "%d:%d" % [level_id, tower_id]

## Levels of all tower abilities for one stage/tower: {"volley": 0..5,
## "reinforce": 0..5, "capacity": 0..5}. Persisted across runs and resumes.
func get_ironwall_tower_abilities(level_id: int, tower_id: int) -> Dictionary:
	var out := {"volley": 0, "reinforce": 0, "capacity": 0}
	var section := get_extra_save(IRONWALL_EXTRA_KEY)
	var table_value: Variant = section.get("tower_abilities", {})
	if typeof(table_value) != TYPE_DICTIONARY:
		return out
	var entry_value: Variant = (table_value as Dictionary).get(_ironwall_ability_key(level_id, tower_id), null)
	if typeof(entry_value) != TYPE_DICTIONARY:
		return out
	var entry: Dictionary = entry_value
	for id in IronwallAbilities.ORDER:
		var ability_id: String = str(id)
		out[ability_id] = clampi(int(entry.get(ability_id, 0)), 0, IronwallAbilities.MAX_LEVEL)
	return out

func get_ironwall_tower_ability_level(level_id: int, tower_id: int, ability_id: String) -> int:
	if not IronwallAbilities.has_id(ability_id):
		return 0
	return int(get_ironwall_tower_abilities(level_id, tower_id).get(ability_id, 0))

## Next-level cost in coins, or -1 when already maxed / unknown id.
func get_ironwall_tower_ability_cost(level_id: int, tower_id: int, ability_id: String) -> int:
	if not IronwallAbilities.has_id(ability_id):
		return -1
	var current: int = get_ironwall_tower_ability_level(level_id, tower_id, ability_id)
	return IronwallAbilities.cost_for_next_level(current)

## Buys/upgrades one tower ability in Ironwall using battle gold first and
## wallet coins only for any shortfall. Returns {ok, reason ("coins"/"max"/
## "invalid"/""), cost, level, ability_id, battle_gold, paid_gold, paid_coins}.
func purchase_ironwall_tower_ability_with_resources(level_id: int, tower_id: int, ability_id: String, battle_gold: float) -> Dictionary:
	return _purchase_ironwall_tower_ability_impl(level_id, tower_id, ability_id, maxf(0.0, battle_gold))

## Backwards-compatible coin-only wrapper (existing tests / callers).
func purchase_ironwall_tower_ability(level_id: int, tower_id: int, ability_id: String) -> Dictionary:
	return _purchase_ironwall_tower_ability_impl(level_id, tower_id, ability_id, 0.0)

func _purchase_ironwall_tower_ability_impl(level_id: int, tower_id: int, ability_id: String, battle_gold: float) -> Dictionary:
	var gold_available: float = maxf(0.0, battle_gold)
	var result := {
		"ok": false,
		"reason": "invalid",
		"cost": 0,
		"level": 0,
		"ability_id": ability_id,
		"battle_gold": gold_available,
		"paid_gold": 0.0,
		"paid_coins": 0,
	}
	if get_ironwall_level(level_id) == null or not IronwallAbilities.has_id(ability_id):
		return result
	var levels := get_ironwall_tower_abilities(level_id, tower_id)
	var current: int = int(levels.get(ability_id, 0))
	result["level"] = current
	var cost: int = IronwallAbilities.cost_for_next_level(current)
	result["cost"] = cost
	if cost < 0:
		result["reason"] = "max"
		return result
	var gold_used := 0.0
	var coins_needed := 0
	if gold_available + 0.0001 >= float(cost):
		gold_used = float(cost)
	else:
		coins_needed = maxi(0, int(ceil(float(cost) - gold_available - 0.0001)))
		gold_used = maxf(0.0, float(cost) - float(coins_needed))
	if coins_needed > _coins:
		result["reason"] = "coins"
		return result
	var section := get_extra_save(IRONWALL_EXTRA_KEY)
	var table := {}
	var table_value: Variant = section.get("tower_abilities", {})
	if typeof(table_value) == TYPE_DICTIONARY:
		table = (table_value as Dictionary).duplicate(true)
	var old_table := table.duplicate(true)
	levels[ability_id] = current + 1
	table[_ironwall_ability_key(level_id, tower_id)] = levels
	section["tower_abilities"] = table
	set_extra_save(IRONWALL_EXTRA_KEY, section)
	var paid := true
	if coins_needed > 0:
		paid = spend_coins(coins_needed)
	else:
		_save_progress()
	if not paid:
		# Defensive rollback (the balance was checked above, so only a
		# concurrent wallet change could reach this).
		section["tower_abilities"] = old_table
		set_extra_save(IRONWALL_EXTRA_KEY, section)
		result["reason"] = "coins"
		return result
	result["ok"] = true
	result["reason"] = ""
	result["level"] = current + 1
	result["paid_gold"] = gold_used
	result["paid_coins"] = coins_needed
	result["battle_gold"] = maxf(0.0, gold_available - gold_used)
	return result

static func _blank_entry() -> Dictionary:
	return {"completed": false, "medal": false, "reward_claimed": false, "wins": 0}

## Read-only lookup; never creates entries. {} when the level was never won.
func _peek(level_id: int, difficulty: int) -> Dictionary:
	var level_entry: Variant = _level_progress.get(str(level_id), null)
	if typeof(level_entry) != TYPE_DICTIONARY:
		return {}
	var value: Variant = (level_entry as Dictionary).get(DifficultyPresets.key_for(difficulty), null)
	if typeof(value) != TYPE_DICTIONARY:
		return {}
	return value as Dictionary

## Writable entry for one level/difficulty (created on demand).
func _entry(level_id: int, difficulty: int) -> Dictionary:
	var key := str(level_id)
	if typeof(_level_progress.get(key, null)) != TYPE_DICTIONARY:
		_level_progress[key] = {}
	var level_entry: Dictionary = _level_progress[key]
	var difficulty_key := DifficultyPresets.key_for(difficulty)
	if typeof(level_entry.get(difficulty_key, null)) != TYPE_DICTIONARY:
		level_entry[difficulty_key] = _blank_entry()
	return level_entry[difficulty_key]

# --- Tutorial --------------------------------------------------------------

func get_tutorial_step() -> int:
	return _tutorial_step

func set_tutorial_step(step: int) -> void:
	if step == _tutorial_step:
		return
	_tutorial_step = step
	_save_progress()

func is_tutorial_skipped() -> bool:
	return _tutorial_skipped

func skip_tutorial() -> void:
	if _tutorial_skipped:
		return
	_tutorial_skipped = true
	_save_progress()

# --- Persistence -----------------------------------------------------------

# --- Royal Buildings -------------------------------------------------------

## Owned level (0 = not bought yet, 1..10 = built/upgraded).
func get_royal_building_level(id: String) -> int:
	if not RoyalBuildings.has_id(id):
		return 0
	return clampi(_as_int(_royal_buildings.get(id, 0), 0), 0, RoyalBuildings.MAX_LEVEL)

func is_royal_building_owned(id: String) -> bool:
	return get_royal_building_level(id) > 0

func get_owned_royal_building_ids() -> Array[String]:
	var ids: Array[String] = []
	for id in RoyalBuildings.ORDER:
		if get_royal_building_level(id) > 0:
			ids.append(id)
	return ids

## Coins needed for the next buy/upgrade step; -1 when already max level.
func get_royal_building_cost(id: String) -> int:
	return RoyalBuildings.cost_for_next_level(id, get_royal_building_level(id))

## Buys (level 0 -> 1) or upgrades (level -> level + 1, cap 10) one Royal
## Building with coins. Returns
## {ok, reason: "" | "unknown" | "max" | "coins", cost, level, upgraded}.
func purchase_royal_building(id: String) -> Dictionary:
	var result := {"ok": false, "reason": "unknown", "cost": 0, "level": 0, "upgraded": false}
	if not RoyalBuildings.has_id(id):
		return result
	var current: int = get_royal_building_level(id)
	result["level"] = current
	if current >= RoyalBuildings.MAX_LEVEL:
		result["reason"] = "max"
		return result
	var cost: int = RoyalBuildings.cost_for_next_level(id, current)
	result["cost"] = cost
	if _coins < cost:
		result["reason"] = "coins"
		return result
	_coins -= cost
	var new_level: int = current + 1
	_royal_buildings[id] = new_level
	_save_progress()
	result["ok"] = true
	result["reason"] = ""
	result["level"] = new_level
	result["upgraded"] = current > 0
	wallet_changed.emit(_coins, _gems)
	royal_buildings_changed.emit()
	return result

func get_royal_production_multiplier() -> float:
	return 1.0 + float(RoyalBuildings.PERCENT_PER_LEVEL * get_royal_building_level(RoyalBuildings.ID_BARRACKS)) / 100.0

func get_royal_income_multiplier() -> float:
	return 1.0 + float(RoyalBuildings.PERCENT_PER_LEVEL * get_royal_building_level(RoyalBuildings.ID_MINT)) / 100.0

func get_royal_march_speed_multiplier() -> float:
	return 1.0 + float(RoyalBuildings.PERCENT_PER_LEVEL * get_royal_building_level(RoyalBuildings.ID_WORKSHOP)) / 100.0

func get_royal_capacity_bonus() -> int:
	return get_royal_building_level(RoyalBuildings.ID_CITADEL)

func get_royal_strike_damage() -> int:
	return get_royal_building_level(RoyalBuildings.ID_BALLISTA)

# --- Shop cosmetics --------------------------------------------------------

## Free items (default color / plain pattern) are always owned.
func is_cosmetic_owned(id: String) -> bool:
	return Cosmetics.has_item(id) and (Cosmetics.is_free(id) or _owned_cosmetics.has(id))

func is_cosmetic_equipped(id: String) -> bool:
	return id == _equipped_color or id == _equipped_pattern or id == _equipped_tower or id == _equipped_unit

func get_equipped_color_id() -> String:
	return _equipped_color

func get_equipped_pattern_id() -> String:
	return _equipped_pattern

func get_equipped_tower_id() -> String:
	return _equipped_tower

func get_equipped_unit_id() -> String:
	return _equipped_unit

func get_cosmetic_price(id: String) -> int:
	return int(Cosmetics.get_item(id).get("price", 0))

## Spends coins, marks the item owned and equips it right away.
## Returns {"ok": bool, "reason": "" | "unknown" | "owned" | "coins"}.
func buy_cosmetic(id: String) -> Dictionary:
	if not Cosmetics.has_item(id):
		return {"ok": false, "reason": "unknown"}
	if is_cosmetic_owned(id):
		return {"ok": false, "reason": "owned"}
	var price: int = get_cosmetic_price(id)
	if _coins < price:
		return {"ok": false, "reason": "coins"}
	_coins -= price
	_owned_cosmetics.append(id)
	_equip_slot(id)
	_save_progress()
	wallet_changed.emit(_coins, _gems)
	cosmetics_changed.emit()
	return {"ok": true, "reason": ""}

## Equips an owned item in its slot (color, pattern, tower or troop skin). False if not owned.
func equip_cosmetic(id: String) -> bool:
	if not is_cosmetic_owned(id):
		return false
	if is_cosmetic_equipped(id):
		return true
	_equip_slot(id)
	_save_progress()
	cosmetics_changed.emit()
	return true

func _equip_slot(id: String) -> void:
	var slot: String = Cosmetics.slot_of(id)
	if slot == Cosmetics.TYPE_PATTERN:
		_equipped_pattern = id
	elif slot == Cosmetics.TYPE_TOWER:
		_equipped_tower = id
	elif slot == Cosmetics.TYPE_UNIT:
		_equipped_unit = id
	else:
		_equipped_color = id
	_apply_cosmetics()

## Pushes the equipped look to TeamColors (towers, soldiers, territory, HUD).
func _apply_cosmetics() -> void:
	var item: Dictionary = Cosmetics.get_item(_equipped_color)
	if item.is_empty():
		item = Cosmetics.get_item(Cosmetics.DEFAULT_COLOR)
	var primary: Color = item["primary"]
	var secondary: Color = item.get("secondary", primary)
	var two_tone: bool = String(item["type"]) == Cosmetics.TYPE_TWO_TONE
	TeamColors.set_player_look(primary, secondary, two_tone, _equipped_pattern)
	TeamColors.set_player_tower(_equipped_tower)
	TeamColors.set_player_unit(_equipped_unit)

func _load_cosmetics(value: Variant) -> void:
	var owned: Array[String] = []
	_owned_cosmetics = owned
	_equipped_color = Cosmetics.DEFAULT_COLOR
	_equipped_pattern = Cosmetics.DEFAULT_PATTERN
	_equipped_tower = Cosmetics.DEFAULT_TOWER
	_equipped_unit = Cosmetics.DEFAULT_UNIT
	if typeof(value) != TYPE_DICTIONARY:
		return
	var dict: Dictionary = value
	var owned_value: Variant = dict.get("owned", [])
	if typeof(owned_value) == TYPE_ARRAY:
		for v in owned_value:
			var id: String = str(v)
			if Cosmetics.has_item(id) and not Cosmetics.is_free(id) and not owned.has(id):
				owned.append(id)
	_owned_cosmetics = owned
	var color_id: String = str(dict.get("color", Cosmetics.DEFAULT_COLOR))
	if is_cosmetic_owned(color_id) and Cosmetics.slot_of(color_id) == Cosmetics.TYPE_COLOR:
		_equipped_color = color_id
	var pattern_id: String = str(dict.get("pattern", Cosmetics.DEFAULT_PATTERN))
	if is_cosmetic_owned(pattern_id) and Cosmetics.slot_of(pattern_id) == Cosmetics.TYPE_PATTERN:
		_equipped_pattern = pattern_id
	var tower_id: String = str(dict.get("tower", Cosmetics.DEFAULT_TOWER))
	if is_cosmetic_owned(tower_id) and Cosmetics.slot_of(tower_id) == Cosmetics.TYPE_TOWER:
		_equipped_tower = tower_id
	var unit_id: String = str(dict.get("unit", Cosmetics.DEFAULT_UNIT))
	if is_cosmetic_owned(unit_id) and Cosmetics.slot_of(unit_id) == Cosmetics.TYPE_UNIT:
		_equipped_unit = unit_id

## TEMPORARY developer helper (shop "DEV +1000" button, debug runs only).
func dev_add_coins(amount: int) -> void:
	if not OS.is_debug_build():
		return
	_coins = maxi(0, _coins + amount)
	_save_progress()
	wallet_changed.emit(_coins, _gems)

## Test hook: switch to another save file and reload from it, so automated
## tests never touch the player's real progress.
func use_save_path(path: String) -> void:
	_store = ProgressStore.new(path)
	_reset_state()
	_load_progress()
	_apply_cosmetics()
	progression_changed.emit()
	wallet_changed.emit(_coins, _gems)
	cosmetics_changed.emit()

func get_save_path() -> String:
	return _store.path if _store != null else SAVE_PATH

func _reset_state() -> void:
	var ids: Array[int] = [1]
	_unlocked_ids = ids
	_tutorial_step = 0
	_tutorial_skipped = false
	_difficulty = DifficultyPresets.Level.NORMAL
	_coins = 0
	_gems = 0
	_level_progress = {}
	_pending_celebration = {}
	_focus_level_id = -1
	_crown_mode = false
	_current_crown_id = -1
	_open_crown_panel_once = false
	_ironwall_mode = false
	_current_ironwall_id = -1
	_open_ironwall_panel_once = false
	_menu_crown_map = false
	_menu_ironwall_map = false
	_extra_save = {}
	_royal_buildings = {}
	_load_cosmetics({})

func _save_progress() -> void:
	if _store == null:
		return
	var data := {
		"unlocked": _unlocked_ids,
		"highest_unlocked": get_highest_unlocked_level_id(),
		"tutorial_step": _tutorial_step,
		"tutorial_skipped": _tutorial_skipped,
		"difficulty": _difficulty,
		"coins": _coins,
		"gems": _gems,
		"levels": _level_progress,
		"cosmetics": {"owned": _owned_cosmetics, "color": _equipped_color, "pattern": _equipped_pattern, "tower": _equipped_tower, "unit": _equipped_unit},
	}
	# Royal Buildings are written only once something was bought, so saves
	# that never used them keep their exact previous shape.
	if not _royal_buildings.is_empty():
		data["royal_buildings"] = _royal_buildings.duplicate(true)
	# System-owned sections (settlement, ...) are written only once they exist,
	# so a player who never opens the village keeps the exact old save file.
	if not _extra_save.is_empty():
		data["extra"] = _extra_save
	_store.save_data(data)

## Loads any save version. Version 1 files (before medals) only had
## unlocked / tutorial / difficulty; every newer key is optional, so old saves
## keep their tutorial state and start with no medals or coins. Level access
## is re-derived from saved victories (per-difficulty unlock rule).
func _load_progress() -> void:
	var parsed := _store.load_data()
	if parsed.is_empty():
		return
	var loaded_ids: Array[int] = []
	var unlocked_value: Variant = parsed.get("unlocked", [])
	if typeof(unlocked_value) == TYPE_ARRAY:
		for v in unlocked_value:
			if _is_number(v) and int(v) > 0 and not loaded_ids.has(int(v)):
				loaded_ids.append(int(v))
	if loaded_ids.size() > 0:
		_unlocked_ids = loaded_ids
	_tutorial_step = maxi(0, _as_int(parsed.get("tutorial_step", 0), 0))
	_tutorial_skipped = _as_bool(parsed.get("tutorial_skipped", false))
	_difficulty = DifficultyPresets.clamp_level(_as_int(parsed.get("difficulty", 1), 1))
	_coins = maxi(0, _as_int(parsed.get("coins", 0), 0))
	_gems = maxi(0, _as_int(parsed.get("gems", 0), 0))
	_level_progress = {}
	var levels_value: Variant = parsed.get("levels", {})
	if typeof(levels_value) == TYPE_DICTIONARY:
		var levels_dict: Dictionary = levels_value
		for level_key in levels_dict:
			var level_id := str(level_key).to_int()
			var raw: Variant = levels_dict[level_key]
			if level_id <= 0 or typeof(raw) != TYPE_DICTIONARY:
				continue
			var raw_dict: Dictionary = raw
			for d in DifficultyPresets.COUNT:
				var source: Variant = raw_dict.get(DifficultyPresets.key_for(d), null)
				if typeof(source) != TYPE_DICTIONARY:
					continue
				var src: Dictionary = source
				# A medal only ever comes from a victory, so either flag means won.
				if not (_as_bool(src.get("completed", false)) or _as_bool(src.get("medal", false))):
					continue
				var entry := _entry(level_id, d)
				entry["completed"] = true
				entry["medal"] = true
				# Missing flag on a won entry = already paid (never pay twice).
				entry["reward_claimed"] = _as_bool(src.get("reward_claimed", true))
				entry["wins"] = maxi(1, _as_int(src.get("wins", 1), 1))
	# Access is decided only by the per-difficulty rule (saved victories); the
	# legacy "unlocked" list is rebuilt from it, so old saves that listed
	# levels without any victory get those levels locked again.
	_refresh_unlocked_ids()
	# Shop cosmetics (optional key; older saves keep the default look).
	_load_cosmetics(parsed.get("cosmetics", {}))
	# Royal Buildings (optional key; older saves own none).
	_royal_buildings = {}
	var royal_value: Variant = parsed.get("royal_buildings", {})
	if typeof(royal_value) == TYPE_DICTIONARY:
		for id_key in (royal_value as Dictionary):
			var id := str(id_key)
			if not RoyalBuildings.has_id(id):
				continue
			var level := clampi(_as_int((royal_value as Dictionary)[id_key], 0), 0, RoyalBuildings.MAX_LEVEL)
			if level > 0:
				_royal_buildings[id] = level
	# Other systems' sections (optional key; missing on old saves).
	_extra_save = {}
	var extra_value: Variant = parsed.get("extra", {})
	if typeof(extra_value) == TYPE_DICTIONARY:
		for key in (extra_value as Dictionary):
			var section: Variant = (extra_value as Dictionary)[key]
			if typeof(section) == TYPE_DICTIONARY:
				_extra_save[str(key)] = (section as Dictionary).duplicate(true)

func _load_reward_config() -> RewardConfigScript:
	if ResourceLoader.exists(REWARD_CONFIG_PATH):
		var config := load(REWARD_CONFIG_PATH) as RewardConfigScript
		if config != null:
			return config
	push_warning("CampaignManager: reward config missing, using defaults")
	return RewardConfigScript.new()

static func _is_number(v: Variant) -> bool:
	return typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT

static func _as_int(v: Variant, fallback: int) -> int:
	if _is_number(v):
		return int(v)
	return fallback

static func _as_bool(v: Variant) -> bool:
	match typeof(v):
		TYPE_BOOL:
			return v
		TYPE_INT, TYPE_FLOAT:
			return v != 0
	return false
