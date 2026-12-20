extends Node
## Autoload singleton: owns all settlement / village state.
##
## State lives inside the existing campaign save file through
## CampaignManager's "extra section" API, so the game still has exactly one
## progress file and one crash-safe writer. The section looks like:
##
##     settlement = {
##         version, last_seen, active, pending, pending_seconds, leftover,
##         villages: {
##             "riverbend": {
##                 unlocked: [0, 1, 2, 3, 4],
##                 plots: { 0: {building: "house", level: 1}, ... },
##             },
##         },
##     }
##
## Coins always move through CampaignManager (get_coins / spend_coins /
## add_coins), so the village shares the campaign wallet and its saves.
##
## Offline income: on launch the manager compares the saved UTC timestamp with
## the clock, caps the difference at eight hours and turns it into a pending
## reward. The pending amount is persisted immediately. Collecting clears the
## pending amount and adds the coins in the same save write, so a reward can
## never be collected twice and a failed write cannot duplicate it.

signal settlement_changed
signal offline_reward_ready(amount: int)
signal reward_collected(amount: int)

const Config := preload("res://scripts/settlement/settlement_config.gd")

const MAX_PENDING := 1_000_000_000

var _data: Dictionary = {}
## True once the settlement section exists in the save (or was created by an
## action this session). Launching with no section never writes one.
var _has_data := false
## Session-only guard: the welcome-back popup is offered once per app run.
var _prompted := false
## Test hook: fixed unix time instead of the system clock (-1 = system clock).
var _now_override := -1

func _ready() -> void:
	reload_from_save()

# --- Loading and saving ----------------------------------------------------

## Re-reads the settlement section from CampaignManager. Used at startup and
## by automated tests after redirecting CampaignManager to a test save path.
func reload_from_save() -> void:
	_prompted = false
	var raw: Dictionary = {}
	if CampaignManager != null:
		raw = CampaignManager.get_extra_save(Config.SAVE_KEY)
	if raw.is_empty():
		_data = {}
		_has_data = false
		return
	_data = _sanitize(raw)
	_has_data = true
	_apply_offline()
	settlement_changed.emit()

## Keeps the section in memory only; the next spend/save writes it out.
func _sync_to_campaign() -> void:
	if not _has_data or _data.is_empty():
		return
	CampaignManager.set_extra_save(Config.SAVE_KEY, _data)

## Writes the section together with the campaign data.
func _save_now() -> void:
	if not _has_data or _data.is_empty():
		return
	_sync_to_campaign()
	CampaignManager.save_progress()

## Commits a mutated state. With a cost, coins are spent in the same save
## write that stores the new state (CampaignManager writes its extra sections
## with the wallet). On failure the pre-change snapshot is restored.
func _commit_and_spend(cost: int, backup: Dictionary) -> bool:
	if cost <= 0:
		_has_data = true
		_save_now()
		return true
	_sync_to_campaign()
	if CampaignManager.spend_coins(cost):
		_has_data = true
		return true
	_data = backup
	if _has_data:
		_sync_to_campaign()
	else:
		CampaignManager.set_extra_save(Config.SAVE_KEY, {})
	return false

func _apply_offline() -> void:
	var now := _now()
	var last_seen := maxi(0, _as_int(_data.get("last_seen", 0), 0))
	var elapsed := 0
	if last_seen > 0 and now > last_seen:
		elapsed = mini(now - last_seen, Config.OFFLINE_CAP_SECONDS)
	# The anchor always moves forward; a clock set backwards yields 0 income
	# and can never produce negative coins.
	_data["last_seen"] = now
	var income := get_total_hourly_income()
	if elapsed > 0 and income > 0:
		var leftover := clampf(_as_float(_data.get("leftover", 0.0), 0.0), 0.0, 3600.0)
		var total_seconds := leftover + float(elapsed)
		var coins := int(floor(float(income) * total_seconds / 3600.0))
		if coins > 0:
			var pending := maxi(0, _as_int(_data.get("pending", 0), 0)) + coins
			_data["pending"] = mini(pending, MAX_PENDING)
			var seconds := maxi(0, _as_int(_data.get("pending_seconds", 0), 0)) + elapsed
			_data["pending_seconds"] = mini(seconds, MAX_PENDING)
			total_seconds -= float(coins) * 3600.0 / float(income)
		_data["leftover"] = clampf(total_seconds, 0.0, 3600.0)
	# Persist the new timestamp immediately so closing the app cannot count
	# the same hours again on the next launch.
	_save_now()
	if get_pending_reward() > 0:
		offline_reward_ready.emit(get_pending_reward())

## Normalizes anything read from disk. Unknown plots, buildings and levels are
## dropped; missing free plots are restored; numbers are clamped. A corrupt
## section can therefore never crash the village or grant negative coins.
func _sanitize(raw: Dictionary) -> Dictionary:
	var data := {
		"version": Config.SAVE_VERSION,
		"last_seen": maxi(0, _as_int(raw.get("last_seen", 0), 0)),
		"active": Config.DEFAULT_VILLAGE,
		"pending": clampi(_as_int(raw.get("pending", 0), 0), 0, MAX_PENDING),
		"pending_seconds": clampi(_as_int(raw.get("pending_seconds", 0), 0), 0, MAX_PENDING),
		"leftover": clampf(_as_float(raw.get("leftover", 0.0), 0.0), 0.0, 3600.0),
		"villages": {},
	}
	var active := str(raw.get("active", Config.DEFAULT_VILLAGE))
	if Config.has_village(active):
		data["active"] = active
	var source: Dictionary = {}
	var villages_value: Variant = raw.get("villages", {})
	if typeof(villages_value) == TYPE_DICTIONARY:
		source = villages_value as Dictionary
	var all_villages: Dictionary = data["villages"]
	for village_id in Config.village_ids():
		all_villages[village_id] = _sanitize_village(village_id, source.get(village_id, {}))
	return data

func _sanitize_village(village_id: String, raw_value: Variant) -> Dictionary:
	var definitions := Config.plots(village_id)
	var valid_ids: Array[int] = []
	var defaults: Array[int] = []
	for info in definitions:
		var id := int(info.get("id", -1))
		if id < 0:
			continue
		valid_ids.append(id)
		if Config.unlocked_by_default(info):
			defaults.append(id)
	var source: Dictionary = {}
	if typeof(raw_value) == TYPE_DICTIONARY:
		source = raw_value as Dictionary
	var unlocked: Array[int] = defaults.duplicate()
	var unlocked_value: Variant = source.get("unlocked", [])
	if typeof(unlocked_value) == TYPE_ARRAY:
		for item in (unlocked_value as Array):
			var id := _as_int(item, -1)
			if valid_ids.has(id) and not unlocked.has(id):
				unlocked.append(id)
	unlocked.sort()
	var plots: Dictionary = {}
	var plots_value: Variant = source.get("plots", {})
	if typeof(plots_value) == TYPE_DICTIONARY:
		var raw_plots: Dictionary = plots_value as Dictionary
		for key in raw_plots.keys():
			var plot_id := _as_int(key, -1)
			if not valid_ids.has(plot_id) or not unlocked.has(plot_id):
				continue
			var entry_value: Variant = raw_plots[key]
			if typeof(entry_value) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = entry_value as Dictionary
			var building_id := str(entry.get("building", ""))
			if not Config.has_building(building_id):
				continue
			var level := clampi(_as_int(entry.get("level", 1), 1), Config.MIN_LEVEL, Config.MAX_LEVEL)
			plots[plot_id] = {"building": building_id, "level": level}
	return {"unlocked": unlocked, "plots": plots}

func _fresh_data() -> Dictionary:
	var data := _sanitize({})
	data["last_seen"] = _now()
	return data

func _ensure_data() -> void:
	if not _data.is_empty():
		_has_data = true
		return
	_data = _fresh_data()
	_has_data = true

func _village_dict(village_id: String) -> Dictionary:
	var villages_value: Variant = _data.get("villages", {})
	var villages: Dictionary = {}
	if typeof(villages_value) == TYPE_DICTIONARY:
		villages = villages_value as Dictionary
	var state_value: Variant = villages.get(village_id, null)
	if typeof(state_value) == TYPE_DICTIONARY:
		return state_value as Dictionary
	return {}

func _unlocked(village_id: String) -> Array:
	var state := _village_dict(village_id)
	if state.is_empty():
		var defaults: Array = []
		for info in Config.plots(village_id):
			if Config.unlocked_by_default(info):
				defaults.append(int(info.get("id", -1)))
		return defaults
	var value: Variant = state.get("unlocked", [])
	if typeof(value) == TYPE_ARRAY:
		return value as Array
	return []

func _plot_table(village_id: String) -> Dictionary:
	var state := _village_dict(village_id)
	var value: Variant = state.get("plots", {})
	if typeof(value) == TYPE_DICTIONARY:
		return value as Dictionary
	return {}

func _plot_entry(village_id: String, plot_id: int) -> Dictionary:
	var table := _plot_table(village_id)
	var value: Variant = table.get(plot_id, null)
	if typeof(value) == TYPE_DICTIONARY:
		return value as Dictionary
	return {}

func _touch() -> void:
	_data["last_seen"] = _now()

func _now() -> int:
	if _now_override > 0:
		return _now_override
	return int(Time.get_unix_time_from_system())

# --- Public state ----------------------------------------------------------

func has_village_data() -> bool:
	return _has_data

func get_active_village_id() -> String:
	var id := str(_data.get("active", Config.DEFAULT_VILLAGE))
	if Config.has_village(id):
		return id
	return Config.DEFAULT_VILLAGE

func set_active_village(village_id: String) -> void:
	if not Config.has_village(village_id):
		return
	if str(_data.get("active", "")) == village_id:
		return
	if _data.is_empty():
		return
	_data["active"] = village_id
	_save_now()

func get_village_name(village_id: String = "") -> String:
	return Config.village_name(_resolve_village(village_id))

func get_plot_count(village_id: String = "") -> int:
	return Config.plot_count(_resolve_village(village_id))

func is_plot_unlocked(plot_id: int, village_id: String = "") -> bool:
	var vid := _resolve_village(village_id)
	var info := Config.plot(vid, plot_id)
	if info.is_empty():
		return false
	if Config.unlocked_by_default(info):
		return true
	return _unlocked(vid).has(plot_id)

## Everything the UI needs about one plot. Empty when the plot does not exist.
func get_plot(plot_id: int, village_id: String = "") -> Dictionary:
	var vid := _resolve_village(village_id)
	var info := Config.plot(vid, plot_id)
	if info.is_empty():
		return {}
	var entry := _plot_entry(vid, plot_id)
	var building_id := str(entry.get("building", ""))
	var level := int(entry.get("level", 0)) if not building_id.is_empty() else 0
	return {
		"id": plot_id,
		"name": str(info.get("name", "Plot")),
		"rect": info.get("rect", Rect2()),
		"cost": Config.plot_cost(vid, plot_id),
		"unlocked": is_plot_unlocked(plot_id, vid),
		"building": building_id,
		"level": level,
	}

func get_unlocked_plot_count(village_id: String = "") -> int:
	var vid := _resolve_village(village_id)
	return _unlocked(vid).size()

func get_building_count(village_id: String = "") -> int:
	var vid := _resolve_village(village_id)
	return _plot_table(vid).size()

func get_free_plot_count(village_id: String = "") -> int:
	var vid := _resolve_village(village_id)
	return maxi(0, get_unlocked_plot_count(vid) - get_building_count(vid))

func get_locked_plot_count(village_id: String = "") -> int:
	var vid := _resolve_village(village_id)
	return maxi(0, Config.plot_count(vid) - get_unlocked_plot_count(vid))

func get_hourly_income(village_id: String = "") -> int:
	var base: int = Config.plots_income(_plot_table(_resolve_village(village_id)))
	# Royal Mint bonus applies to the whole village's coin income.
	return int(round(float(base) * CampaignManager.get_royal_income_multiplier()))

func get_total_hourly_income() -> int:
	var total := 0
	for village_id in Config.village_ids():
		total += get_hourly_income(village_id)
	return total

func get_pending_reward() -> int:
	return maxi(0, _as_int(_data.get("pending", 0), 0))

func get_pending_seconds() -> int:
	return maxi(0, _as_int(_data.get("pending_seconds", 0), 0))

func has_pending_reward() -> bool:
	return get_pending_reward() > 0

func was_reward_prompted() -> bool:
	return _prompted

func mark_reward_prompted() -> void:
	_prompted = true

## Full copy of the normalized state, for save diagnostics and tests.
func get_state_snapshot() -> Dictionary:
	return _data.duplicate(true)

# --- Mutations -------------------------------------------------------------

## Buys a locked plot permanently. Returns false on unknown/already owned
## plots or an unaffordable price; nothing changes in those cases.
func buy_plot(plot_id: int, village_id: String = "") -> bool:
	var vid := _resolve_village(village_id)
	var info := Config.plot(vid, plot_id)
	if info.is_empty():
		return false
	if is_plot_unlocked(plot_id, vid):
		return false
	var cost := Config.plot_cost(vid, plot_id)
	if cost <= 0 or CampaignManager.get_coins() < cost:
		return false
	_ensure_data()
	var backup := _data.duplicate(true)
	var unlocked := _unlocked(vid)
	if not unlocked.has(plot_id):
		unlocked.append(plot_id)
		unlocked.sort()
	_touch()
	if not _commit_and_spend(cost, backup):
		return false
	settlement_changed.emit()
	return true

## Builds a level-1 building on an owned, empty plot.
func build(plot_id: int, building_id: String, village_id: String = "") -> bool:
	var vid := _resolve_village(village_id)
	if Config.plot(vid, plot_id).is_empty() or not Config.has_building(building_id):
		return false
	if not is_plot_unlocked(plot_id, vid):
		return false
	if not _plot_entry(vid, plot_id).is_empty():
		return false
	var cost := Config.build_cost(building_id)
	if CampaignManager.get_coins() < cost:
		return false
	_ensure_data()
	var backup := _data.duplicate(true)
	var table := _plot_table(vid)
	table[plot_id] = {"building": building_id, "level": Config.MIN_LEVEL}
	_touch()
	if not _commit_and_spend(cost, backup):
		return false
	settlement_changed.emit()
	return true
## Upgrades the building on a plot by one level (max level 3).
func upgrade(plot_id: int, village_id: String = "") -> bool:
	var vid := _resolve_village(village_id)
	var entry := _plot_entry(vid, plot_id)
	if entry.is_empty():
		return false
	var building_id := str(entry.get("building", ""))
	var level := clampi(_as_int(entry.get("level", 1), 1), Config.MIN_LEVEL, Config.MAX_LEVEL)
	if level >= Config.MAX_LEVEL:
		return false
	var cost := Config.upgrade_cost(building_id, level)
	if cost < 0 or CampaignManager.get_coins() < cost:
		return false
	_ensure_data()
	var backup := _data.duplicate(true)
	var table := _plot_table(vid)
	table[plot_id] = {"building": building_id, "level": level + 1}
	_touch()
	if not _commit_and_spend(cost, backup):
		return false
	settlement_changed.emit()
	return true

## Credits the pending offline reward exactly once. The pending amount is
## cleared in the same save write that adds the coins.
func collect_pending_reward() -> int:
	var amount := get_pending_reward()
	if amount <= 0:
		return 0
	_ensure_data()
	_data["pending"] = 0
	_data["pending_seconds"] = 0
	_data["last_seen"] = _now()
	_sync_to_campaign()
	CampaignManager.add_coins(amount)
	reward_collected.emit(amount)
	settlement_changed.emit()
	return amount

## Called when leaving the village: the offline clock starts now, so time
## spent browsing the village is not paid out as time away.
func note_exit() -> void:
	if not _has_data or _data.is_empty():
		return
	_touch()
	_save_now()

# --- Helpers ---------------------------------------------------------------

func _resolve_village(village_id: String) -> String:
	if not village_id.is_empty() and Config.has_village(village_id):
		return village_id
	return get_active_village_id()

static func _as_int(value: Variant, fallback: int) -> int:
	if typeof(value) == TYPE_INT:
		return value
	if typeof(value) == TYPE_FLOAT:
		return int(value)
	if typeof(value) == TYPE_STRING or typeof(value) == TYPE_STRING_NAME:
		var text := str(value)
		if text.is_valid_int():
			return text.to_int()
	return fallback

static func _as_float(value: Variant, fallback: float) -> float:
	if typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT:
		return float(value)
	if typeof(value) == TYPE_STRING:
		var text := str(value)
		if text.is_valid_float():
			return text.to_float()
	return fallback

# --- Test helpers ----------------------------------------------------------

## Fixes the clock used by offline calculations. Pass -1 to use the system.
func set_now_override(unix_time: int) -> void:
	_now_override = unix_time
